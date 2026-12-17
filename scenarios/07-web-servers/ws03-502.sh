ID=ws03; TOPIC=web-servers; LEVEL=medium; TYPE=fix; TIME=20
TITLE="502 Bad Gateway"
DESC="nginx reverse-proxies /api/ to a Python backend (api-backend.service).
Every request to http://localhost/api/health returns 502 Bad Gateway.

Task: make http://localhost/api/health return {\"status\": \"ok\"}.

Check: sadcheck"
HINTS=("502 = nginx could not get a valid answer from the upstream. Check /var/log/nginx/error.log and whether the backend is running at all."
       "Compare the port in proxy_pass with the port the backend listens on (ss -ltnp).")
SOLUTION="1) api-backend.service fails: WorkingDirectory=/srv/api-backend doesn't exist (the code is in /opt/api-backend).
   Fix the unit, daemon-reload, restart. 2) nginx proxy_pass points to 127.0.0.1:9100, the backend listens on 9001.
   Fix proxy_pass, nginx -t, systemctl reload nginx."
setup() {
  mkdir -p /opt/api-backend
  cat > /opt/api-backend/app.py <<'PY'
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.rstrip("/").endswith("/health"):
            b=json.dumps({"status":"ok"}).encode(); self.send_response(200)
        else:
            b=b'{"error":"not found"}'; self.send_response(404)
        self.send_header("Content-Type","application/json"); self.end_headers(); self.wfile.write(b)
HTTPServer(("127.0.0.1", 9001), H).serve_forever()
PY
  printf '[Unit]\nDescription=API backend\n[Service]\nWorkingDirectory=/srv/api-backend\nExecStart=/usr/bin/python3 app.py\nRestart=on-failure\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/api-backend.service
  cat > /etc/nginx/sites-available/default <<'N'
server {
    listen 80 default_server;
    root /var/www/html;
    location /api/ { proxy_pass http://127.0.0.1:9100; proxy_set_header Host $host; }
}
N
  systemctl daemon-reload; systemctl enable api-backend 2>/dev/null; systemctl start api-backend 2>/dev/null
  systemctl enable --now nginx 2>/dev/null; true
}
check() {
  need "api-backend active" systemctl is-active api-backend
  need "/api/health returns status ok" bash -c 'curl -s localhost/api/health | jq -e ".status == \"ok\""'
}
solve() { sed -i 's|WorkingDirectory=/srv/api-backend|WorkingDirectory=/opt/api-backend|' /etc/systemd/system/api-backend.service; systemctl daemon-reload; systemctl restart api-backend; sed -i 's/9100/9001/' /etc/nginx/sites-available/default; systemctl reload nginx; sleep 1; }
