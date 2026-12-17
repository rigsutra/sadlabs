ID=nw01; TOPIC=networking; LEVEL=medium; TYPE=fix; TIME=15
TITLE="It's always DNS (or is it?)"
DESC="The internal API runs on this machine at port 8000. Clients reach it as
http://api.internal:8000/. Since a 'hardening' change, curl hangs or says it
could not resolve the host.

Task: make 'curl http://api.internal:8000/' return 'api ok'.

Check: sadcheck"
HINTS=("'getent hosts api.internal' shows what the system resolver returns. 'dig' only asks DNS and bypasses /etc/hosts!"
       "The order of name sources is set in /etc/nsswitch.conf ('hosts:' line). Then look at /etc/hosts.")
SOLUTION="Two problems: /etc/nsswitch.conf has 'hosts: dns' (the 'files' source was removed, so /etc/hosts
is ignored), and /etc/hosts maps api.internal to a wrong IP. Fix to 'hosts: files dns' and
'127.0.0.1 api.internal'. Remember: dig/nslookup query DNS only, getent follows nsswitch."
setup() {
  mkdir -p /opt/api
  cat > /opt/api/api.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"api ok\n")
HTTPServer(("127.0.0.1", 8000), H).serve_forever()
PY
  systemd-run --unit=api python3 /opt/api/api.py >/dev/null; wait_port 8000
  echo "10.99.99.99 api.internal" >> /etc/hosts
  sed -i 's/^hosts:.*/hosts:          dns/' /etc/nsswitch.conf
}
check() {
  need "getent resolves api.internal to a local address" bash -c 'getent hosts api.internal | grep -qE "^(127\.|::1)"'
  need "curl http://api.internal:8000/ says 'api ok'" bash -c 'curl -s --max-time 3 http://api.internal:8000/ | grep -q "api ok"'
  need "localhost still resolves" getent hosts localhost
}
solve() { sed -i 's/^hosts:.*/hosts:          files dns/' /etc/nsswitch.conf; sed -i '/api.internal/d' /etc/hosts 2>/dev/null || { grep -v api.internal /etc/hosts > /tmp/h; cat /tmp/h > /etc/hosts; }; echo "127.0.0.1 api.internal" >> /etc/hosts; }
