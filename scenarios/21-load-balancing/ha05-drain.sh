ID=ha05; TOPIC=load-balancing; LEVEL=medium; TYPE=do; TIME=25
TITLE="Drain a backend without downtime"
DESC="HAProxy on :80 balances across app1, app2 and app3 (127.0.0.1:9101-9103), in backend 'apps'.
app2's host needs maintenance. Restarting HAProxy is NOT allowed (its main process ID must not change),
but a reload is fine. app2 must keep running; it just must receive no new requests.

Task: take app2 out of rotation while app1 and app3 keep serving every request.

Check: sadcheck"
HINTS=("HAProxy has a runtime API on a UNIX 'stats socket' (global section, level admin). You may have to add it, then reload."
       "Send commands with: echo 'help' | nc -U <socket> -N. Look for 'set server <backend>/<server> state ...'.")
SOLUTION="Add to global: stats socket /run/haproxy/admin.sock mode 660 level admin; haproxy -c; systemctl reload haproxy (master PID unchanged).
Then: echo 'set server apps/app2 state drain' | nc -U /run/haproxy/admin.sock -N   (or state maint).
Verify: echo 'show servers state apps' | nc -U ... -N ; curl loop shows only app1 and app3."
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
    server app1 127.0.0.1:9101 check
    server app2 127.0.0.1:9102 check
    server app3 127.0.0.1:9103 check
H
  systemctl enable --now haproxy 2>/dev/null; sleep 2
  systemctl show -p MainPID --value haproxy > /root/.sad/pid
}
check() {
  need "haproxy PID unchanged (not restarted)" bash -c '[ "$(systemctl show -p MainPID --value haproxy)" = "$(cat /root/.sad/pid)" ]'
  need "app2 process still running" bash -c '[ "$(curl -s -m 3 127.0.0.1:9102/)" = app2 ]'
  local r; r=$(spread 30)
  need "app2 receives no new requests" bash -c "[ \"\$(awk '\$2==\"app2\"{print \$1}' <<<'$r')\" = '' ]"
  need "app1 and app3 serve all 30 requests" bash -c "[ \"\$(awk '\$2==\"app1\"||\$2==\"app3\"{s+=\$1} END{print s}' <<<'$r')\" = 30 ]"
  need "app2 is still configured (drained, not deleted)" bash -c 'grep -q "server app2" /etc/haproxy/haproxy.cfg'
}
solve() {
  sed -i 's|^    log /dev/log local0|    log /dev/log local0\n    stats socket /run/haproxy/admin.sock mode 660 level admin|' /etc/haproxy/haproxy.cfg
  haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null && systemctl reload haproxy; sleep 1
  echo 'set server apps/app2 state drain' | nc -U -N /run/haproxy/admin.sock >/dev/null; sleep 0.5
}
