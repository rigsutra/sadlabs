ID=pm03; TOPIC=monitoring; LEVEL=medium; TYPE=do; TIME=30
TITLE="Write the alert rules"
DESC="Prometheus (port 9090) scrapes this host's node exporter as job 'node' and
already loads every file matching /etc/prometheus/rules/*.yml (the directory is
empty). Nobody gets paged for anything. The data volume /data is a small disk.

Task: create a rule file in /etc/prometheus/rules/ with two alerts:
  - InstanceDown   : a scrape target is down (up == 0) for 30 seconds
  - HighDiskUsage  : the filesystem mounted on /data is more than 85% used
Every alert needs a 'severity' label (InstanceDown: critical, HighDiskUsage:
warning). The file must pass promtool and be loaded by the running Prometheus.
The checker will fill /data and stop the exporter, and expects the alerts to
become pending or firing.

Check: sadcheck"
HINTS=("Rule file shape: groups: - name: x / rules: - alert: Name / expr: ... / for: 30s / labels: {severity: ...}. Validate with 'promtool check rules FILE'.",
       "Disk usage ratio: 1 - node_filesystem_avail_bytes{mountpoint=\"/data\"} / node_filesystem_size_bytes{mountpoint=\"/data\"}. After saving the file, tell Prometheus to reload and look at /api/v1/rules.")
SOLUTION="/etc/prometheus/rules/alerts.yml:
groups:
- name: host
  rules:
  - alert: InstanceDown
    expr: up == 0
    for: 30s
    labels: {severity: critical}
  - alert: HighDiskUsage
    expr: 1 - node_filesystem_avail_bytes{mountpoint=\"/data\"} / node_filesystem_size_bytes{mountpoint=\"/data\"} > 0.85
    for: 10s
    labels: {severity: warning}
Then promtool check rules, and systemctl reload prometheus."
setup() {
  mkdisk /data 50 -m 0
  mkdir -p /etc/prometheus/rules; rm -f /etc/prometheus/rules/*
  systemctl start prometheus-node-exporter
  cat > /etc/prometheus/prometheus.yml <<'Y'
global:
  scrape_interval: 2s
  evaluation_interval: 2s

rule_files:
  - /etc/prometheus/rules/*.yml

scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
  - job_name: node
    static_configs:
      - targets: ['localhost:9100']
Y
  systemctl restart prometheus
  wait_port 9090; wait_port 9100
}
_pm03_state() { # name -> state of that alert in /api/v1/alerts ("" if none)
  curl -s localhost:9090/api/v1/alerts | jq -r --arg n "$1" '[.data.alerts[] | select(.labels.alertname==$n) | .state] | first // ""'
}
_pm03_wait() { # name secs -> wait for pending/firing
  local i s
  for i in $(seq 1 "$2"); do s=$(_pm03_state "$1"); [ "$s" = pending ] || [ "$s" = firing ] && return 0; sleep 1; done; return 1
}
check() {
  local f=/etc/prometheus/rules/*.yml
  need "a rule file exists in /etc/prometheus/rules/" bash -c 'ls /etc/prometheus/rules/*.yml'
  ls $f >/dev/null 2>&1 || return
  need "promtool check rules passes" promtool check rules $f
  local r; r=$(curl -s localhost:9090/api/v1/rules)
  need "InstanceDown is loaded in Prometheus" bash -c "echo '$r' | jq -e '[.data.groups[].rules[] | select(.name==\"InstanceDown\")] | length > 0'"
  need "HighDiskUsage is loaded in Prometheus" bash -c "echo '$r' | jq -e '[.data.groups[].rules[] | select(.name==\"HighDiskUsage\")] | length > 0'"
  need "InstanceDown has a severity label" bash -c "echo '$r' | jq -e '[.data.groups[].rules[] | select(.name==\"InstanceDown\") | .labels.severity] | first | length > 0'"
  need "HighDiskUsage has a severity label" bash -c "echo '$r' | jq -e '[.data.groups[].rules[] | select(.name==\"HighDiskUsage\") | .labels.severity] | first | length > 0'"
  # quiet while healthy
  rm -f /data/fill; systemctl start prometheus-node-exporter; sleep 3
  local i
  for i in $(seq 1 20); do [ -z "$(_pm03_state HighDiskUsage)$(_pm03_state InstanceDown)" ] && break; sleep 1; done
  need "no alert fires while everything is healthy" bash -c '[ -z "'"$(_pm03_state HighDiskUsage)$(_pm03_state InstanceDown)"'" ]'
  # disk condition
  local sz used want; read -r sz used < <(df -k --output=size,used /data | tail -1)
  want=$(( sz * 92 / 100 - used )); fallocate -l "${want}K" /data/fill
  need "HighDiskUsage becomes pending/firing when /data is 92% full" _pm03_wait HighDiskUsage 60
  rm -f /data/fill
  for i in $(seq 1 30); do [ -z "$(_pm03_state HighDiskUsage)" ] && break; sleep 1; done
  # instance down
  systemctl stop prometheus-node-exporter
  need "InstanceDown becomes pending/firing when the exporter stops" _pm03_wait InstanceDown 60
  systemctl start prometheus-node-exporter
}
solve() {
  cat > /etc/prometheus/rules/alerts.yml <<'Y'
groups:
  - name: host
    rules:
      - alert: InstanceDown
        expr: up == 0
        for: 30s
        labels:
          severity: critical
      - alert: HighDiskUsage
        expr: 1 - node_filesystem_avail_bytes{mountpoint="/data"} / node_filesystem_size_bytes{mountpoint="/data"} > 0.85
        for: 10s
        labels:
          severity: warning
Y
  promtool check rules /etc/prometheus/rules/alerts.yml
  systemctl reload prometheus; sleep 3
}
