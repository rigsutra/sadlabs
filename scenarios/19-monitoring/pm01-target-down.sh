ID=pm01; TOPIC=monitoring; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Prometheus says the node target is DOWN"
DESC="Prometheus (port 9090) is running and should be scraping this host's
node exporter under the job name 'node'. The dashboard shows no host metrics,
and the target is listed as down.

Task: make every target of the job 'node' report health 'up' in Prometheus.
The node exporter itself is fine, don't change how it runs.

Check: sadcheck"
HINTS=("Ask Prometheus: curl -s localhost:9090/api/v1/targets | jq '.data.activeTargets[] | {job:.labels.job, url:.scrapeUrl, health, lastError}'. lastError tells you why.",
       "Find out where the exporter really listens (ss -ltnp) and what path serves metrics (curl localhost:PORT/...). Edit /etc/prometheus/prometheus.yml, check it with promtool, then reload.")
SOLUTION="The job 'node' in /etc/prometheus/prometheus.yml has two faults: the target port
(9101, the exporter listens on 9100) and metrics_path (/metric, should be /metrics).
Fix both, 'promtool check config /etc/prometheus/prometheus.yml', then
'systemctl reload prometheus' and wait a few seconds for a scrape."
setup() {
  systemctl start prometheus-node-exporter
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 2s
  evaluation_interval: 2s

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']

  - job_name: node
    metrics_path: /metric
    static_configs:
      - targets: ['localhost:9101']
Y
  systemctl restart prometheus
  wait_port 9090; wait_port 9100
}
check() {
  need "prometheus is running" systemctl is-active prometheus
  need "node exporter is running" systemctl is-active prometheus-node-exporter
  local i j
  for i in $(seq 1 20); do
    j=$(curl -s localhost:9090/api/v1/targets 2>/dev/null)
    echo "$j" | jq -e '[.data.activeTargets[] | select(.labels.job=="node")] | length > 0 and all(.health=="up")' >/dev/null 2>&1 && break
    sleep 1
  done
  need "job 'node' has at least one target" bash -c "echo '$j' | jq -e '[.data.activeTargets[] | select(.labels.job==\"node\")] | length > 0'"
  need "all 'node' targets are up" bash -c "echo '$j' | jq -e '[.data.activeTargets[] | select(.labels.job==\"node\")] | all(.health==\"up\")'"
  need "node_cpu_seconds_total is queryable" bash -c "curl -s 'localhost:9090/api/v1/query?query=count(node_cpu_seconds_total)' | jq -e '.data.result[0].value[1] | tonumber > 0'"
}
solve() {
  sed -i "s/9101/9100/; s#/metric\$#/metrics#" /etc/prometheus/prometheus.yml
  promtool check config /etc/prometheus/prometheus.yml
  systemctl reload prometheus
}
