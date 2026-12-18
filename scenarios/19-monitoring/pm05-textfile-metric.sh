ID=pm05; TOPIC=monitoring; LEVEL=medium; TYPE=do; TIME=25
TITLE="Export the backup timestamp"
DESC="/usr/local/bin/nightly-backup.sh runs every night and archives some
files. When it silently stops working nobody notices for weeks. Prometheus
(port 9090) already scrapes node exporter as job 'node'.

Task: make the script publish a gauge named
backup_last_success_timestamp_seconds (Unix time of the last successful run) so
it can be queried in Prometheus. Use node exporter's textfile collector; do
not run another exporter. The metric must only be written when the backup
succeeds. The checker removes any old metric file, runs the script, and then
queries Prometheus.

Check: sadcheck"
HINTS=("node_exporter reads *.prom files from one directory. Find it: ps -o args= -C prometheus-node-exporter ; prometheus-node-exporter --help | grep -A1 textfile",
       "File content: '# TYPE name gauge' then 'name VALUE'. Write to a temp name in the same directory and mv it into place, and make sure the exporter's user (prometheus) can read the result. node_textfile_scrape_error tells you if parsing or reading failed.")
SOLUTION="Debian's textfile directory is /var/lib/prometheus/node-exporter (files must end in .prom and be readable by user prometheus).
At the end of the script's success path:
  t=\$(mktemp /var/lib/prometheus/node-exporter/.backup.XXXXXX)
  printf '# TYPE backup_last_success_timestamp_seconds gauge\\nbackup_last_success_timestamp_seconds %s\\n' \"\$(date +%s)\" > \$t
  chmod 644 \$t; mv \$t /var/lib/prometheus/node-exporter/backup.prom
Run the script once and query the metric."
setup() {
  mkdir -p /var/backups/nightly
  cat > /usr/local/bin/nightly-backup.sh <<'S'
#!/bin/bash
# Nightly backup: archive config files.
set -e
dest=/var/backups/nightly/etc-$(date +%F).tar.gz
tar -czf "$dest" /etc/hostname /etc/hosts /etc/os-release 2>/dev/null
echo "$(date -Is) backup ok: $dest" >> /var/log/nightly-backup.log
S
  chmod 755 /usr/local/bin/nightly-backup.sh
  rm -f /var/lib/prometheus/node-exporter/*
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
    static_configs:
      - targets: ['localhost:9100']
Y
  systemctl restart prometheus
  wait_port 9090; wait_port 9100
}
check() {
  local d=/var/lib/prometheus/node-exporter now v i
  need "nightly-backup.sh is executable" test -x /usr/local/bin/nightly-backup.sh
  grep -l backup_last_success_timestamp_seconds $d/* 2>/dev/null | xargs -r rm -f
  now=$(date +%s)
  need "script still succeeds" /usr/local/bin/nightly-backup.sh
  need "a .prom file was written to the textfile directory" bash -c "grep -l backup_last_success_timestamp_seconds $d/*.prom"
  for i in $(seq 1 20); do
    v=$(curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=backup_last_success_timestamp_seconds' | jq -r '.data.result[0].value[1] // empty')
    [ -n "$v" ] && break; sleep 1
  done
  need "metric is visible in Prometheus" test -n "$v"
  need "metric value is the time of this run" bash -c "[ -n '$v' ] && [ \$(printf %.0f '$v') -ge $((now-2)) ] && [ \$(printf %.0f '$v') -le \$(( \$(date +%s)+2 )) ]"
  need "textfile collector reports no errors" bash -c "curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=max(node_textfile_scrape_error)' | jq -e '.data.result[0].value[1] == \"0\"'"
}
solve() {
  cat >> /usr/local/bin/nightly-backup.sh <<'S'
d=/var/lib/prometheus/node-exporter
t=$(mktemp "$d/.backup.XXXXXX")
printf '# HELP backup_last_success_timestamp_seconds Unix time of last successful backup.\n# TYPE backup_last_success_timestamp_seconds gauge\nbackup_last_success_timestamp_seconds %s\n' "$(date +%s)" > "$t"
chmod 644 "$t"; mv "$t" "$d/backup.prom"
S
}
