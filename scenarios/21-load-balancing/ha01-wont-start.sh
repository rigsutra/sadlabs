ID=ha01; TOPIC=load-balancing; LEVEL=easy; TYPE=fix; TIME=15
TITLE="HAProxy won't start"
DESC="Three backends (app1, app2, app3) run on 127.0.0.1:9101-9103. HAProxy should
balance http://localhost/ across them, but haproxy.service is failing.

Task: make HAProxy start and spread requests over all three backends.

Check: sadcheck"
HINTS=("Never guess: 'haproxy -c -f /etc/haproxy/haproxy.cfg' prints each error with a line number. Fix them one at a time."
       "Every default_backend / use_backend must name a backend section that exists, and bind needs a valid address:port.")
SOLUTION="haproxy -c -f /etc/haproxy/haproxy.cfg reports two problems: the bind port is invalid, and default_backend
points to a backend that does not exist (the section is named differently). Fix both, re-run haproxy -c until
it passes, then systemctl restart haproxy (it was not running, so reload is not enough)."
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
    maxconn 2000
defaults
    mode http
    timeout connect 3s
    timeout client 30s
    timeout server 30s
frontend web
    bind *:80x
    default_backend app_pool
backend apps
    balance roundrobin
    server app1 127.0.0.1:9101
    server app2 127.0.0.1:9102
    server app3 127.0.0.1:9103
H
  systemctl enable haproxy 2>/dev/null; systemctl start haproxy 2>/dev/null; true
}
check() {
  need "haproxy config is valid" haproxy -c -f /etc/haproxy/haproxy.cfg
  need "haproxy.service is active" systemctl is-active haproxy
  local r; r=$(spread 30)
  need "all 30 requests succeed" bash -c "! grep -q FAIL <<<'$r' && [ \"\$(awk '{s+=\$1} END{print s}' <<<'$r')\" = 30 ]"
  for b in app1 app2 app3; do
    need "$b receives traffic" bash -c "[ \"\$(awk -v k=$b '\$2==k{print \$1}' <<<'$r')\" -ge 5 ] 2>/dev/null"
  done
}
solve() {
  sed -i 's/bind \*:80x/bind *:80/; s/default_backend app_pool/default_backend apps/' /etc/haproxy/haproxy.cfg
  haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null && systemctl restart haproxy; sleep 1
}
