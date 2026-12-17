ID=pr03; TOPIC=processes; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Address already in use"
DESC="The 'app' systemd service should serve 'APP OK' on port 8080, but it is
failed. Someone ran a quick test server earlier and forgot about it.

Task: get app.service running and serving on http://localhost:8080.

Check: sadcheck"
HINTS=("systemctl status app / journalctl -u app tell you why it failed."
       "Who holds the port? ss -ltnp 'sport = :8080' or fuser -v 8080/tcp")
SOLUTION="journalctl -u app shows 'Address already in use'. 'ss -ltnp | grep 8080' shows a stray
'python3 -m http.server'. Kill it (fuser -k 8080/tcp), then 'systemctl restart app'."
setup() {
  mkdir -p /opt/app
  cat > /opt/app/server.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"APP OK\n")
HTTPServer(("0.0.0.0", 8080), H).serve_forever()
PY
  cat > /etc/systemd/system/app.service <<'U'
[Unit]
Description=Main app
[Service]
ExecStart=/usr/bin/python3 /opt/app/server.py
[Install]
WantedBy=multi-user.target
U
  systemctl daemon-reload; systemctl enable app 2>/dev/null
  (cd /tmp && setsid python3 -m http.server 8080 >/dev/null 2>&1 </dev/null &)
  sleep 1; systemctl start app; sleep 0.5
}
check() {
  need "app.service is active" systemctl is-active app
  need "port 8080 answers 'APP OK'" bash -c 'curl -s --max-time 3 localhost:8080 | grep -q "APP OK"'
}
solve() { fuser -k 8080/tcp; sleep 0.5; systemctl restart app; sleep 1; }
