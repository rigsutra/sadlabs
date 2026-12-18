ID=pm02; TOPIC=monitoring; LEVEL=medium; TYPE=investigate; TIME=25
TITLE="PromQL detective: who is throwing 5xx?"
DESC="A small web app exposes metrics on 127.0.0.1:8000/metrics, including the
counter http_requests_total{path,status}. Customers report errors, but nobody
knows which endpoint is the worst right now. Prometheus (port 9090) is running
but does not know about the app yet.

Task: get Prometheus scraping the app (job name of your choice), then find the
path with the highest CURRENT rate of 5xx responses (all 5xx status codes
summed, measured over the last minute). Write that path, for example /api/x,
into ~/mysolution.

Beware: lifetime totals and single status codes can mislead you.

Check: sadcheck"
HINTS=("Add a scrape job for localhost:8000 in /etc/prometheus/prometheus.yml and reload. Then confirm: curl -s 'localhost:9090/api/v1/query?query=http_requests_total' | jq '.data.result | length'",
       "Counters only go up, so use rate(...[1m]). Regex on labels: status=~\"5..\". Aggregate: sum by (path) (...). Wrap with sort_desc() to see the worst first.")
SOLUTION="1) Add to scrape_configs: - job_name: app / static_configs: - targets: ['localhost:8000'], reload prometheus.
2) Query: sort_desc(sum by (path) (rate(http_requests_total{status=~\"5..\"}[1m])))
   The first path is the answer; write it to ~/mysolution."
setup() {
  local paths=(/api/users /api/orders /api/login /api/search /api/cart /healthz)
  local sh; sh=$(printf '%s\n' "${paths[@]}" | shuf)
  local p; mapfile -t p <<<"$sh"
  # p[0] = real culprit (highest summed 5xx rate); p[1] = biggest single 5xx code but lower sum;
  # p[2] = huge old 5xx total, quiet now; p[3] = very high traffic, mostly 2xx/4xx
  expect "${p[0]}"
  mkdir -p /opt/app
  cat > /opt/app/app.py <<PY
import threading, time
from http.server import BaseHTTPRequestHandler, HTTPServer
# path -> {status: [counter, rate_per_second]}
D = {
  "${p[0]}": {"200": [900, 5.0], "500": [10, 0.8], "502": [5, 0.7], "503": [4, 0.7]},
  "${p[1]}": {"200": [800, 4.0], "500": [40, 1.3], "404": [20, 0.5]},
  "${p[2]}": {"200": [700, 3.0], "500": [250000, 0.0], "503": [90000, 0.0]},
  "${p[3]}": {"200": [50000, 40.0], "404": [3000, 6.0], "400": [900, 3.0]},
  "${p[4]}": {"200": [300, 1.0], "503": [2, 0.1]},
  "${p[5]}": {"200": [100, 0.5]},
}
def tick():
    last = time.time()
    while True:
        time.sleep(0.25)
        now = time.time(); dt = now - last; last = now
        for st in D.values():
            for v in st.values():
                v[0] += v[1] * dt
threading.Thread(target=tick, daemon=True).start()
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_response(404); self.end_headers(); return
        out = ["# HELP http_requests_total Total HTTP requests.", "# TYPE http_requests_total counter"]
        for path, st in D.items():
            for code, v in st.items():
                out.append('http_requests_total{path="%s",status="%s"} %.3f' % (path, code, v[0]))
        b = ("\n".join(out) + "\n").encode()
        self.send_response(200); self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", 8000), H).serve_forever()
PY
  printf '[Unit]\nDescription=Demo web app\n[Service]\nExecStart=/usr/bin/python3 /opt/app/app.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/demo-app.service
  systemctl daemon-reload; systemctl start demo-app
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 2s
  evaluation_interval: 2s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
Y
  systemctl restart prometheus
  wait_port 9090; wait_port 8000
}
check() {
  need "demo-app is running" systemctl is-active demo-app
  local i n
  for i in $(seq 1 15); do
    n=$(curl -s 'localhost:9090/api/v1/query?query=count(http_requests_total)' | jq -r '.data.result[0].value[1] // 0')
    [ "$n" -gt 0 ] 2>/dev/null && break; sleep 1
  done
  need "Prometheus has scraped http_requests_total" test "${n:-0}" -gt 0
  check_answer
}
solve() {
  cat >> /etc/prometheus/prometheus.yml <<'Y'

  - job_name: app
    static_configs:
      - targets: ['localhost:8000']
Y
  systemctl reload prometheus; sleep 8
  curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=sort_desc(sum by (path) (rate(http_requests_total{status=~"5.."}[1m])))' \
    | jq -r '.data.result[0].metric.path' > "$ANSWER"
  chown admin: "$ANSWER" 2>/dev/null || true
}
