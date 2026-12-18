ID=cp08; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=120
TITLE="Capstone: SLO alerting that pages the right people"
DESC="Checkout broke last night and nobody was paged. Build the monitoring for it with the
Prometheus stack on this server: scrape, record, alert and route.

Already running: checkout (metrics on 127.0.0.1:8000/metrics), node exporter (:9100),
Prometheus (:9090, /etc/prometheus/prometheus.yml), Alertmanager (:9093, /etc/prometheus/alertmanager.yml),
and the on-call webhook (:5001; POSTs to /page wake someone up, POSTs to /ticket open a ticket).
/data is the checkout data disk.

1. Scrape: jobs 'checkout' (127.0.0.1:8000) and 'node' (127.0.0.1:9100), all targets up.
   scrape_interval and evaluation_interval 5s or less.
2. Record (rule files in /etc/prometheus/rules/, loaded by Prometheus, valid for promtool):
     job:checkout_requests:rate1m       total request rate over 1m, for job checkout
     job:checkout_errors:ratio_rate1m   share of requests with a 5xx code over 1m (0 to 1)
3. Alert (each with labels.severity and annotations summary and runbook_url):
     CheckoutErrorBudgetBurn  error ratio above 5% for 30s          severity=page
     CheckoutDown             the checkout target is down for 30s   severity=page
     DataDiskAlmostFull       /data more than 90% used for 30s      severity=ticket
4. Route: Prometheus sends alerts to Alertmanager on 127.0.0.1:9093. Alertmanager sends
   severity=page to http://127.0.0.1:5001/page and severity=ticket to http://127.0.0.1:5001/ticket
   (tickets must never page), grouped by alertname, group_wait 10s or less. amtool check-config passes.

The checker runs a fire drill: it makes checkout return errors, fills /data and then stops checkout,
and expects each alert to arrive at the right webhook. Check: sadcheck (takes 3 to 5 minutes)"
HINTS=("Start with the targets page: curl -s localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job: .labels.job, health}'. Reload after edits: systemctl reload prometheus (or restart)."
       "Ratio of 5xx: sum(rate(http_requests_total{job=\"checkout\",code=~\"5..\"}[1m])) / sum(rate(http_requests_total{job=\"checkout\"}[1m])). Recording rules use 'record:' instead of 'alert:'."
       "Disk usage for a mount: 1 - node_filesystem_avail_bytes{mountpoint=\"/data\"} / node_filesystem_size_bytes{mountpoint=\"/data\"}"
       "Alertmanager: route: {receiver: ticket, group_by: [alertname], group_wait: 5s, routes: [{matchers: ['severity=\"page\"'], receiver: page}]}; receivers with webhook_configs: [{url: ...}]. Validate: amtool check-config /etc/prometheus/alertmanager.yml"
       "Prometheus needs: alerting: {alertmanagers: [{static_configs: [{targets: ['127.0.0.1:9093']}]}]} and rule_files: ['/etc/prometheus/rules/*.yml']")
SOLUTION="prometheus.yml: global scrape_interval/evaluation_interval 5s; rule_files /etc/prometheus/rules/*.yml; alerting to 127.0.0.1:9093;
jobs checkout (127.0.0.1:8000) and node (127.0.0.1:9100).
rules/checkout.yml:
  - record: job:checkout_requests:rate1m
    expr: sum(rate(http_requests_total{job=\"checkout\"}[1m]))
  - record: job:checkout_errors:ratio_rate1m
    expr: sum(rate(http_requests_total{job=\"checkout\",code=~\"5..\"}[1m])) / sum(rate(http_requests_total{job=\"checkout\"}[1m]))
  - alert: CheckoutErrorBudgetBurn, expr: job:checkout_errors:ratio_rate1m > 0.05, for: 30s, severity page
  - alert: CheckoutDown, expr: up{job=\"checkout\"} == 0, for: 30s, severity page
  - alert: DataDiskAlmostFull, expr: 1 - node_filesystem_avail_bytes{mountpoint=\"/data\"} / node_filesystem_size_bytes{mountpoint=\"/data\"} > 0.9, for: 30s, severity ticket
  (each with annotations summary and runbook_url)
alertmanager.yml: route receiver ticket, group_by [alertname], group_wait 5s, child route matchers severity=\"page\" -> receiver page;
receivers page/ticket with webhook_configs urls .../page and .../ticket. Then systemctl restart prometheus prometheus-alertmanager.
Recording rules make SLO math cheap and reusable; severity labels decide who gets woken up."

prom() { curl -s --max-time 5 "http://127.0.0.1:9090/api/v1/$1"; }
pq() { curl -s --max-time 5 --data-urlencode "query=$1" http://127.0.0.1:9090/api/v1/query | jq -r '.data.result[0].value[1] // empty'; }
loglines() { cat /var/log/pager/$1.log 2>/dev/null | wc -l; }
wait_hook() { # wait_hook page|ticket AlertName since-line seconds
  local i; for i in $(seq 1 "$4"); do
    tail -n +$(($3+1)) /var/log/pager/$1.log 2>/dev/null | grep -q "\"alertname\":\"$2\"" && return 0; sleep 1
  done; return 1
}

setup() {
  mkdisk /data 60
  mkdir -p /opt/checkout /opt/pager /var/log/pager /etc/prometheus/rules /run/checkout
  rm -f /etc/prometheus/rules/*
  cat > /opt/checkout/checkout.py <<'PY'
import os, random, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
counts = {("/pay", "200"): 0, ("/pay", "500"): 0, ("/cart", "200"): 0, ("/cart", "503"): 0}
lock = threading.Lock()
def traffic():
    while True:
        bad = os.path.exists("/run/checkout/fail")
        for h in ("/pay", "/cart"):
            for _ in range(4):
                err = bad and random.random() < 0.3
                code = ("500" if h == "/pay" else "503") if err else "200"
                with lock: counts[(h, code)] += 1
        time.sleep(0.5)
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_response(404); self.end_headers(); return
        out = ["# HELP http_requests_total Requests served.", "# TYPE http_requests_total counter"]
        with lock:
            for (h, c), v in sorted(counts.items()):
                out.append('http_requests_total{handler="%s",code="%s"} %d' % (h, c, v))
        body = ("\n".join(out) + "\n").encode()
        self.send_response(200); self.send_header("Content-Type", "text/plain; version=0.0.4"); self.end_headers(); self.wfile.write(body)
    def log_message(self, *a): pass
threading.Thread(target=traffic, daemon=True).start()
ThreadingHTTPServer(("127.0.0.1", 8000), H).serve_forever()
PY
  cat > /opt/pager/pager.py <<'PY'
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode()
        name = self.path.strip("/") or "unknown"
        if name not in ("page", "ticket"): name = "unknown"
        try: body = json.dumps(json.loads(body), separators=(",", ":"))
        except ValueError: pass
        with open("/var/log/pager/%s.log" % name, "a") as f: f.write(body.replace("\n", " ") + "\n")
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok")
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", 5001), H).serve_forever()
PY
  printf '[Unit]\nDescription=checkout service\n[Service]\nExecStart=/usr/bin/python3 /opt/checkout/checkout.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/checkout.service
  printf '[Unit]\nDescription=on-call webhook\n[Service]\nExecStart=/usr/bin/python3 /opt/pager/pager.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/pager.service
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 1m
  evaluation_interval: 1m

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
Y
  cat > /etc/prometheus/alertmanager.yml <<'Y'
route:
  receiver: nobody
  group_wait: 5m

receivers:
  - name: nobody
Y
  echo 'ARGS=""' > /etc/default/prometheus
  echo 'ARGS="--cluster.listen-address="' > /etc/default/prometheus-alertmanager
  systemctl daemon-reload
  systemctl enable --now checkout pager prometheus prometheus-node-exporter prometheus-alertmanager 2>/dev/null
  wait_port 8000; wait_port 9090; wait_port 9093
}

check() {
  local f n before_p before_t; export -f prom

  milestone "1. Scrape"
  need "global scrape_interval <= 5s" bash -c "prom status/config | jq -r .data.yaml | awk '/^global:/{g=1;next} /^[^ ]/{g=0} g && /scrape_interval:/{print \$2}' | grep -qE '^([1-5]s|[0-9]+ms)\$'"
  need "global evaluation_interval <= 5s" bash -c "prom status/config | jq -r .data.yaml | awk '/^global:/{g=1;next} /^[^ ]/{g=0} g && /evaluation_interval:/{print \$2}' | grep -qE '^([1-5]s|[0-9]+ms)\$'"
  for j in checkout node; do
    need "job '$j' is scraped and up" bash -c "prom targets | jq -e '[.data.activeTargets[] | select(.labels.job==\"$j\" and .health==\"up\")] | length > 0'"
  done

  milestone "2. Record"
  need "rule files in /etc/prometheus/rules pass promtool" bash -c "ls /etc/prometheus/rules/*.y*ml && promtool check rules /etc/prometheus/rules/*.y*ml"
  local rate ratio
  for _ in $(seq 1 30); do rate=$(pq job:checkout_requests:rate1m); ratio=$(pq job:checkout_errors:ratio_rate1m); [ -n "$rate" ] && [ -n "$ratio" ] && break; sleep 2; done
  need "job:checkout_requests:rate1m is one summed series, in requests/second" bash -c "[ \"\$(curl -s --max-time 5 --data-urlencode 'query=count(job:checkout_requests:rate1m)' http://127.0.0.1:9090/api/v1/query | jq -r '.data.result[0].value[1]')\" = 1 ] && awk -v v='$rate' 'BEGIN{exit !(v>2 && v<30)}'"
  need "job:checkout_errors:ratio_rate1m is 0 while healthy" awk -v v="$ratio" 'BEGIN{exit !(v!="" && v>=0 && v<0.01)}'

  milestone "3. Alert"
  for n in CheckoutErrorBudgetBurn:page CheckoutDown:page DataDiskAlmostFull:ticket; do
    need "alert ${n%:*} loaded: severity=${n#*:}, summary, runbook_url" bash -c "prom rules | jq -e '[.data.groups[].rules[] | select(.type==\"alerting\" and .name==\"${n%:*}\" and .labels.severity==\"${n#*:}\" and (.annotations.summary|length>0) and (.annotations.runbook_url|length>0))] | length == 1'"
  done
  need "nothing firing while healthy" bash -c "prom alerts | jq -e '[.data.alerts[] | select(.state==\"firing\" and (.labels.alertname|test(\"^(Checkout|DataDisk)\")))] | length == 0'"

  milestone "4. Route"
  need "amtool check-config passes" amtool check-config /etc/prometheus/alertmanager.yml
  need "Prometheus sends to Alertmanager on 9093" bash -c "prom alertmanagers | jq -e '[.data.activeAlertmanagers[].url | select(test(\"(127.0.0.1|localhost):9093\"))] | length > 0'"

  milestone "5. Fire drill"
  if [ "$N_BAD" -gt 0 ]; then bad "fire drill skipped: make milestones 1-4 pass first"; return; fi
  before_p=$(loglines page); before_t=$(loglines ticket)
  touch /run/checkout/fail
  local avail; avail=$(df -BM --output=avail /data | tail -1 | tr -dc 0-9)
  dd if=/dev/zero of=/data/.drill bs=1M count=$((avail - 1)) status=none 2>/dev/null
  need "errors page on-call: CheckoutErrorBudgetBurn at /page" wait_hook page CheckoutErrorBudgetBurn "$before_p" 180
  need "full disk opens a ticket: DataDiskAlmostFull at /ticket" wait_hook ticket DataDiskAlmostFull "$before_t" 90
  rm -f /run/checkout/fail /data/.drill
  need "the disk alert never paged" bash -c "! tail -n +$((before_p+1)) /var/log/pager/page.log 2>/dev/null | grep -q '\"alertname\":\"DataDiskAlmostFull\"'"
  before_p=$(loglines page)
  systemctl stop checkout
  need "checkout down pages on-call: CheckoutDown at /page" wait_hook page CheckoutDown "$before_p" 150
  systemctl start checkout
}

solve() {
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 5s
  evaluation_interval: 5s
rule_files:
  - /etc/prometheus/rules/*.yml
alerting:
  alertmanagers:
    - static_configs:
        - targets: ['127.0.0.1:9093']
scrape_configs:
  - job_name: prometheus
    static_configs: [{targets: ['localhost:9090']}]
  - job_name: checkout
    static_configs: [{targets: ['127.0.0.1:8000']}]
  - job_name: node
    static_configs: [{targets: ['127.0.0.1:9100']}]
Y
  cat > /etc/prometheus/rules/checkout.yml <<'Y'
groups:
  - name: checkout-slo
    rules:
      - record: job:checkout_requests:rate1m
        expr: sum(rate(http_requests_total{job="checkout"}[1m]))
      - record: job:checkout_errors:ratio_rate1m
        expr: sum(rate(http_requests_total{job="checkout",code=~"5.."}[1m])) / sum(rate(http_requests_total{job="checkout"}[1m]))
      - alert: CheckoutErrorBudgetBurn
        expr: job:checkout_errors:ratio_rate1m > 0.05
        for: 30s
        labels: {severity: page}
        annotations: {summary: "Checkout 5xx ratio is {{ $value | humanizePercentage }}", runbook_url: "https://runbooks.example/checkout-errors"}
      - alert: CheckoutDown
        expr: up{job="checkout"} == 0
        for: 30s
        labels: {severity: page}
        annotations: {summary: "Checkout target is down", runbook_url: "https://runbooks.example/checkout-down"}
      - alert: DataDiskAlmostFull
        expr: 1 - node_filesystem_avail_bytes{mountpoint="/data"} / node_filesystem_size_bytes{mountpoint="/data"} > 0.9
        for: 30s
        labels: {severity: ticket}
        annotations: {summary: "/data is {{ $value | humanizePercentage }} full", runbook_url: "https://runbooks.example/data-disk"}
Y
  cat > /etc/prometheus/alertmanager.yml <<'Y'
route:
  receiver: ticket
  group_by: [alertname]
  group_wait: 5s
  group_interval: 10s
  repeat_interval: 1h
  routes:
    - matchers: ['severity="page"']
      receiver: page
receivers:
  - name: page
    webhook_configs: [{url: 'http://127.0.0.1:5001/page'}]
  - name: ticket
    webhook_configs: [{url: 'http://127.0.0.1:5001/ticket'}]
Y
  systemctl restart prometheus prometheus-alertmanager
  wait_port 9090; wait_port 9093
  sleep 20
}
