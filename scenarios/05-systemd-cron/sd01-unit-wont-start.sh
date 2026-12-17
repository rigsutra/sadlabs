ID=sd01; TOPIC=systemd-cron; LEVEL=easy; TYPE=fix; TIME=15
TITLE="inventory.service won't start"
DESC="A new service was installed with /etc/systemd/system/inventory.service but
it never came up. It should answer 'inventory up' on http://localhost:8081.

Task: make inventory.service run, AND start automatically at boot. Keep it
running as the dedicated non-root user named in the unit.

Check: sadcheck"
HINTS=("systemctl status inventory and journalctl -u inventory -e show the exact error."
       "After you edit a unit file, run 'systemctl daemon-reload'. 'enable' is about boot, 'start' is about now.")
SOLUTION="Two bugs: ExecStart points to /usr/bin/python (Debian only has python3), and User=inventory
doesn't exist. Fix ExecStart, 'useradd -r -s /usr/sbin/nologin inventory', 'systemctl daemon-reload',
'systemctl enable --now inventory'."
setup() {
  mkdir -p /opt/inventory
  cat > /opt/inventory/app.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"inventory up\n")
HTTPServer(("127.0.0.1", 8081), H).serve_forever()
PY
  cat > /etc/systemd/system/inventory.service <<'U'
[Unit]
Description=Inventory API
After=network.target

[Service]
User=inventory
WorkingDirectory=/opt/inventory
ExecStart=/usr/bin/python /opt/inventory/app.py
Restart=on-failure

[Install]
WantedBy=multi-user.target
U
  systemctl daemon-reload; systemctl start inventory 2>/dev/null; true
}
check() {
  need "inventory.service active" systemctl is-active inventory
  need "inventory.service enabled" systemctl is-enabled inventory
  need "runs as user inventory" bash -c '[ "$(ps -o user= -p $(systemctl show -p MainPID --value inventory))" = inventory ]'
  need "answers 'inventory up'" bash -c 'curl -s localhost:8081 | grep -q "inventory up"'
}
solve() { useradd -r -s /usr/sbin/nologin inventory; sed -i 's|/usr/bin/python |/usr/bin/python3 |' /etc/systemd/system/inventory.service; systemctl daemon-reload; systemctl enable --now inventory; sleep 1; }
