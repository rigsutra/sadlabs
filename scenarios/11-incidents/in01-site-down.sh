ID=in01; TOPIC=incidents; LEVEL=hard; TYPE=fix; TIME=40
TITLE="Friday 17:55: the shop is down"
DESC="Pager: 'shop.example.com returns 502'. Architecture on this box:

  nginx (:80)  --proxy-->  http://app.backend:7000  (orders-app.service, Python)
  orders-app reads /etc/orders-app/config.json

Several things are wrong. Nobody knows what changed.

Task: make http://localhost/ return 'Order service OK', with nginx and
orders-app both active and enabled (they must survive a reboot).

Check: sadcheck"
HINTS=("Work from the outside in: curl -v localhost -> nginx error.log -> is the upstream name resolvable? -> is the backend running? -> backend logs."
       "Three faults: name resolution of the upstream, the backend's config file, and the backend's boot state.")
SOLUTION="1) /etc/hosts maps app.backend to 10.0.0.250 (old IP): change it to 127.0.0.1, then reload nginx
   (nginx resolves upstream names at start/reload).
2) orders-app crashes: /etc/orders-app/config.json has a trailing comma (python -m json.tool shows it). Fix it.
3) orders-app.service is disabled. systemctl enable --now orders-app.
A useful habit: 'systemctl --failed' and 'journalctl -p err -b' first."
setup() {
  mkdir -p /etc/orders-app /opt/orders-app
  printf '{\n  "port": 7000,\n  "message": "Order service OK",\n}\n' > /etc/orders-app/config.json
  cat > /opt/orders-app/app.py <<'PY'
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
cfg = json.load(open("/etc/orders-app/config.json"))
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write((cfg["message"]+"\n").encode())
HTTPServer(("127.0.0.1", cfg["port"]), H).serve_forever()
PY
  printf '[Unit]\nDescription=Orders app\nAfter=network.target\n[Service]\nExecStart=/usr/bin/python3 /opt/orders-app/app.py\nRestart=on-failure\nRestartSec=2\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/orders-app.service
  echo "10.0.0.250 app.backend" >> /etc/hosts
  cat > /etc/nginx/sites-available/default <<'N'
server {
    listen 80 default_server;
    location / { proxy_pass http://app.backend:7000; proxy_connect_timeout 2s; }
}
N
  systemctl daemon-reload; systemctl start orders-app 2>/dev/null; systemctl enable --now nginx 2>/dev/null; true
}
check() {
  need "orders-app active" systemctl is-active orders-app
  need "orders-app enabled" systemctl is-enabled orders-app
  need "nginx active and enabled" bash -c 'systemctl is-active nginx && systemctl is-enabled nginx'
  need "http://localhost/ says 'Order service OK'" bash -c 'curl -s --max-time 5 localhost/ | grep -q "Order service OK"'
}
solve() {
  grep -v app.backend /etc/hosts > /tmp/h; echo "127.0.0.1 app.backend" >> /tmp/h; cat /tmp/h > /etc/hosts
  printf '{\n  "port": 7000,\n  "message": "Order service OK"\n}\n' > /etc/orders-app/config.json
  systemctl enable orders-app; systemctl restart orders-app; systemctl reload nginx; sleep 1
}
