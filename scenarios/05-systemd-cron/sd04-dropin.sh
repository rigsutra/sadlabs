ID=sd04; TOPIC=systemd-cron; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Crash loop: payments.service"
DESC="payments.service (installed by a package in /lib/systemd/system) crashes at
start and systemd gave up restarting it. Its config lives in /etc/payments/env.

Task: make payments.service run (http://localhost:8082 answers 'payments ok').
Do NOT modify /lib/systemd/system/payments.service. Package upgrades would
overwrite it. Use the systemd way to override vendor units.

Check: sadcheck"
HINTS=("journalctl -u payments shows why it exits. Compare with what's in /etc/payments/env."
       "'systemctl edit payments' creates a drop-in override. After repeated crashes you may also need 'systemctl reset-failed payments'.")
SOLUTION="The app needs PAYMENTS_DB_URL, which is in /etc/payments/env, but the unit never loads it.
systemctl edit payments   ->   [Service]
                               EnvironmentFile=/etc/payments/env
(creates /etc/systemd/system/payments.service.d/override.conf). Then:
systemctl reset-failed payments; systemctl restart payments.  StartLimitBurst stopped the restart loop."
setup() {
  mkdir -p /etc/payments /opt/payments
  echo 'PAYMENTS_DB_URL=postgres://pay@db.internal/pay' > /etc/payments/env
  cat > /opt/payments/app.py <<'PY'
import os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
if not os.environ.get("PAYMENTS_DB_URL"):
    print("FATAL: PAYMENTS_DB_URL is not set", file=sys.stderr); sys.exit(1)
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"payments ok\n")
HTTPServer(("127.0.0.1", 8082), H).serve_forever()
PY
  cat > /lib/systemd/system/payments.service <<'U'
[Unit]
Description=Payments API
StartLimitIntervalSec=60
StartLimitBurst=3
[Service]
ExecStart=/usr/bin/python3 /opt/payments/app.py
Restart=always
RestartSec=1
[Install]
WantedBy=multi-user.target
U
  md5sum /lib/systemd/system/payments.service > /root/.sad/unit.md5
  systemctl daemon-reload; systemctl enable payments 2>/dev/null; systemctl start payments; sleep 6
}
check() {
  need "vendor unit file unchanged" md5sum -c --quiet /root/.sad/unit.md5
  need "a drop-in override exists" bash -c 'ls /etc/systemd/system/payments.service.d/*.conf'
  need "payments.service active" systemctl is-active payments
  need "answers 'payments ok'" bash -c 'curl -s localhost:8082 | grep -q "payments ok"'
}
solve() { mkdir -p /etc/systemd/system/payments.service.d; printf '[Service]\nEnvironmentFile=/etc/payments/env\n' > /etc/systemd/system/payments.service.d/override.conf; systemctl daemon-reload; systemctl reset-failed payments; systemctl restart payments; sleep 1; }
