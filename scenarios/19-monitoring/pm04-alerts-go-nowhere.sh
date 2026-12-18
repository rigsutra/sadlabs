ID=pm04; TOPIC=monitoring; LEVEL=medium; TYPE=fix; TIME=30
TITLE="Alerts go nowhere"
DESC="An alert called TestAlert is always firing on purpose, to prove the paging
path works. Nobody has been notified. The on-call webhook receiver
(pm-webhook.service, port 9095) writes every POST body it gets to
/var/log/webhook.log, and that log is empty.

Task: make the real chain work end to end: Prometheus -> Alertmanager ->
webhook. The webhook log must contain an Alertmanager notification for
TestAlert. Posting to the webhook by hand does not count.

Check: sadcheck"
HINTS=("Check each hop. Prometheus: curl -s localhost:9090/api/v1/alertmanagers | jq . ; Alertmanager: curl -s localhost:9093/api/v2/alerts | jq . and 'amtool check-config /etc/prometheus/alertmanager.yml'.",
       "Three separate faults: where Prometheus sends alerts, which receiver the route selects, and the receiver's URL. After editing, reload both daemons (systemctl reload ...).")
SOLUTION="1) prometheus.yml: alerting.alertmanagers targets must be localhost:9093 (it pointed at 9094, the cluster port).
2) alertmanager.yml: route.receiver was 'blackhole' (no integrations); set it to 'ops-webhook'.
3) ops-webhook url port was 9199; the receiver listens on 9095.
Reload: systemctl reload prometheus prometheus-alertmanager. Notification arrives within ~15s."
setup() {
  mkdir -p /etc/prometheus/rules
  rm -f /etc/prometheus/rules/*
  cat > /etc/prometheus/rules/test.yml <<'Y'
groups:
  - name: test
    rules:
      - alert: TestAlert
        expr: vector(1)
        labels:
          severity: page
        annotations:
          summary: "Always-on test alert"
Y
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 2s
  evaluation_interval: 2s

alerting:
  alertmanagers:
    - static_configs:
        - targets: ['localhost:9094']

rule_files:
  - /etc/prometheus/rules/*.yml

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
Y
  cat > /etc/prometheus/alertmanager.yml <<'Y'
route:
  receiver: blackhole
  group_by: [alertname]
  group_wait: 3s
  group_interval: 5s
  repeat_interval: 1h

receivers:
  - name: blackhole
  - name: ops-webhook
    webhook_configs:
      - url: http://127.0.0.1:9199/alert
Y
  mkdir -p /opt/hook; : > /var/log/webhook.log; chmod 644 /var/log/webhook.log
  cat > /opt/hook/hook.py <<'PY'
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        try: body = json.dumps(json.loads(body), separators=(",", ":"))
        except ValueError: pass
        with open("/var/log/webhook.log", "a") as f: f.write(body.replace("\n", " ") + "\n")
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", 9095), H).serve_forever()
PY
  printf '[Unit]\nDescription=On-call webhook receiver\n[Service]\nExecStart=/usr/bin/python3 /opt/hook/hook.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/pm-webhook.service
  systemctl daemon-reload; systemctl enable --now pm-webhook 2>/dev/null
  echo 'ARGS="--rules.alert.resend-delay=5s"' > /etc/default/prometheus
  echo 'ARGS="--cluster.listen-address="' > /etc/default/prometheus-alertmanager
  systemctl restart prometheus prometheus-alertmanager
  wait_port 9090; wait_port 9093; wait_port 9095
}
check() {
  need "pm-webhook.service is running" systemctl is-active pm-webhook
  need "prometheus is running" systemctl is-active prometheus
  need "alertmanager is running" systemctl is-active prometheus-alertmanager
  need "alertmanager config is valid" amtool check-config /etc/prometheus/alertmanager.yml
  _w() { local i; for i in $(seq 1 60); do bash -c "$1" >/dev/null 2>&1 && return 0; sleep 1; done; return 1; }
  local c1="curl -s localhost:9090/api/v1/alertmanagers | jq -e '.data.activeAlertmanagers | length > 0'"
  local c2="curl -s localhost:9093/api/v2/alerts | jq -e '[.[] | select(.labels.alertname==\"TestAlert\")] | length > 0'"
  local c3="jq -e 'select(.version==\"4\" and .groupKey != null and any(.alerts[]; .labels.alertname==\"TestAlert\"))' /var/log/webhook.log"
  _w "$c1"; need "prometheus sees an active alertmanager" bash -c "$c1"
  _w "$c2"; need "alertmanager received TestAlert" bash -c "$c2"
  _w "$c3"; need "webhook log has an Alertmanager notification for TestAlert" bash -c "$c3"
}
solve() {
  sed -i 's/9094/9093/' /etc/prometheus/prometheus.yml
  sed -i 's/receiver: blackhole/receiver: ops-webhook/; s/9199/9095/' /etc/prometheus/alertmanager.yml
  systemctl reload prometheus prometheus-alertmanager
}
