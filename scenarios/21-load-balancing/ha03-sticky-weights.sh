ID=ha03; TOPIC=load-balancing; LEVEL=medium; TYPE=do; TIME=25
TITLE="Sticky sessions and a bigger backend"
DESC="HAProxy on :80 balances round-robin across app1, app2 and big (127.0.0.1:9101-9103).
'big' is a machine with twice the capacity of the others. A shopping cart lives in each
backend's memory, so a returning client must keep landing on the same backend.

Task:
  1. Clients that return with the cookie HAProxy gave them stay on the same backend
  2. For brand-new clients, 'big' receives about twice as many requests as each of the others

Check: sadcheck"
HINTS=("Persistence: 'cookie NAME insert indirect nocache' in the backend, plus 'cookie VALUE' on each server line."
       "Proportions: the 'weight' keyword on server lines (default 1).")
SOLUTION="In the backend: cookie SRV insert indirect nocache. On the servers: server app1 ... cookie app1 / server app2 ... cookie app2 /
server big ... cookie big weight 2 (others keep weight 1 or give them 100 and big 200). haproxy -c; systemctl reload haproxy.
Verify with curl -c jar -b jar in a loop (stays) and without cookies (2:1:1)."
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
  mkbackends app1:9101 app2:9102 big:9103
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
    server app1 127.0.0.1:9101 check
    server app2 127.0.0.1:9102 check
    server big  127.0.0.1:9103 check
H
  systemctl enable --now haproxy 2>/dev/null; sleep 2
}
check() {
  need "haproxy active" systemctl is-active haproxy
  local s j first got bad=0
  for s in 1 2 3 4 5 6; do
    j=$(mktemp); first=$(curl -s -m 3 -c "$j" -b "$j" 127.0.0.1/)
    for _ in $(seq 1 8); do got=$(curl -s -m 3 -c "$j" -b "$j" 127.0.0.1/); [ "$got" = "$first" ] || bad=1; done
    rm -f "$j"
  done
  need "6 clients each stay on one backend across 9 requests" [ "$bad" = 0 ]
  local r b a2 a1
  r=$(spread 120)
  b=$(cnt big <<<"$r"); a1=$(cnt app1 <<<"$r"); a2=$(cnt app2 <<<"$r")
  need "fresh clients: big gets ~2x each other backend (big=$b app1=$a1 app2=$a2)" \
    bash -c "[ $b -ge 50 ] && [ $b -le 70 ] && [ $a1 -ge 20 ] && [ $a1 -le 40 ] && [ $a2 -ge 20 ] && [ $a2 -le 40 ]"
}
solve() {
  sed -i 's|^    balance roundrobin|    balance roundrobin\n    cookie SRV insert indirect nocache|; s|server app1 \(.*\) check|server app1 \1 check cookie app1|; s|server app2 \(.*\) check|server app2 \1 check cookie app2|; s|server big  \(.*\) check|server big  \1 check cookie big weight 2|' /etc/haproxy/haproxy.cfg
  haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null && systemctl reload haproxy; sleep 2
}
