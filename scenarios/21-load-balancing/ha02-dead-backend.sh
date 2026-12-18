ID=ha02; TOPIC=load-balancing; LEVEL=medium; TYPE=fix; TIME=20
TITLE="The balancer keeps feeding a dead backend"
DESC="HAProxy on :80 balances across app1, app2, app3 (127.0.0.1:9101-9103).
app3 is broken: it is running but answers every request, /health included, with HTTP 500.
About one request in three to http://localhost/ fails. app3 must stay broken (the
application team is still fixing it).

Task: make HAProxy stop sending traffic to the broken backend so that every request succeeds,
and bring app3 back automatically once it recovers.

Check: sadcheck"
HINTS=("HAProxy sends traffic to every server unless told to probe it. Look for the 'check' keyword on server lines and 'option httpchk'."
       "Health checks run every 'inter' (default 2s) and a server goes down after 'fall' failures (default 3): give it a few seconds.")
SOLUTION="Add 'option httpchk GET /health' to the backend and 'check' (optionally 'inter 1s fall 2 rise 2') to each server line.
haproxy -c, systemctl reload haproxy, wait for the checks, then watch: echo 'show stat' | nc -U <socket>, or just curl in a loop.
app3 shows DOWN and receives nothing; removing the broken flag brings it back after 'rise' successes."
# mkbackends NAME:PORT ... : tiny python backends (units lb-NAME) that answer with their own name
mkbackends() {
  mkdir -p /opt/lb /run/lb
  cat > /opt/lb/backend.py <<'PY'
import os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
NAME, PORT = sys.argv[1], int(sys.argv[2])
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        broken = os.path.exists("/run/lb/%s.broken" % NAME)
        if self.path.startswith("/headers"):
            b = "".join("%s: %s\n" % (k, v) for k, v in self.headers.items() if k.lower().startswith("x-forwarded")).encode()
            code = 200
        elif broken:
            b, code = b"error\n", 500
        elif self.path.startswith("/health"):
            b, code = b"ok\n", 200
        else:
            b, code = (NAME + "\n").encode(), 200
        self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
PY
  local s n p
  for s in "$@"; do
    n=${s%%:*}; p=${s##*:}
    printf '[Unit]\nDescription=Backend %s\n[Service]\nExecStart=/usr/bin/python3 /opt/lb/backend.py %s %s\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' "$n" "$n" "$p" > /etc/systemd/system/lb-$n.service
  done
  systemctl daemon-reload
  for s in "$@"; do systemctl enable --now lb-${s%%:*} 2>/dev/null; wait_port ${s##*:}; done
}
# spread N : count of answers per backend name from N fresh requests to URL (default http://127.0.0.1/)
spread() { local n=$1 u=${2:-http://127.0.0.1/} i; for i in $(seq 1 "$n"); do curl -s -m 3 "$u" || echo FAIL; done | sort | uniq -c; }
cnt() { awk -v k="$1" '$2==k{print $1; f=1} END{if(!f)print 0}'; }
setup() {
  mkbackends app1:9101 app2:9102 app3:9103
  cat > /etc/haproxy/haproxy.cfg <<'H'
global
    log /dev/log local0
defaults
    mode http
    timeout connect 3s
    timeout client 30s
    timeout server 30s
frontend web
    bind *:80
    default_backend apps
backend apps
    balance roundrobin
    server app1 127.0.0.1:9101
    server app2 127.0.0.1:9102
    server app3 127.0.0.1:9103
H
  touch /run/lb/app3.broken
  systemctl enable --now haproxy 2>/dev/null; sleep 1
}
check() {
  need "app3 is still broken (not 'fixed' by hiding it)" bash -c '[ "$(curl -s -o /dev/null -w %{http_code} 127.0.0.1:9103/health)" = 500 ]'
  need "haproxy active" systemctl is-active haproxy
  local r i ok=0 s
  for i in 1 2 3 4 5 6; do   # health checks need time to notice: retry for ~15s
    s=$(for _ in $(seq 1 30); do curl -s -m 3 -o /dev/null -w '%{http_code}\n' 127.0.0.1/; done | sort | uniq -c | tr -s ' ' | tr '\n' ';')
    [ "$s" = " 30 200;" ] && { ok=1; break; }
    sleep 3
  done
  need "30 consecutive requests all return 200" [ "$ok" = 1 ]
  r=$(spread 20)
  need "app1 and app2 both still serve" bash -c "[ \"\$(awk '\$2==\"app1\"{print \$1}' <<<'$r')\" -ge 3 ] && [ \"\$(awk '\$2==\"app2\"{print \$1}' <<<'$r')\" -ge 3 ]"
}
solve() {
  sed -i 's|^    balance roundrobin|    balance roundrobin\n    option httpchk GET /health|; s|\(server app. 127.0.0.1:910.\)$|\1 check inter 1s fall 2 rise 2|' /etc/haproxy/haproxy.cfg
  haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null && systemctl reload haproxy; sleep 4
}
