ID=pm06; TOPIC=monitoring; LEVEL=medium; TYPE=fix; TIME=25
TITLE="The metrics database eats its disk"
DESC="Prometheus stores its data on a dedicated 100 MB volume mounted at
/srv/tsdb (see storage.tsdb.path in /etc/default/prometheus). It keeps data
for the default retention, the volume is already filling up, and a full disk
would kill monitoring.

Task: bound the TSDB so it cannot outgrow the volume. Set retention in
/etc/default/prometheus so that the running Prometheus reports either a
size limit of at most 80 MB, or a time retention of 1 day or less. Keep the
data path and keep Prometheus running and healthy.

Check: sadcheck"
HINTS=("See what the running server uses: curl -s localhost:9090/api/v1/status/flags | jq '.data | with_entries(select(.key|test(\"retention|tsdb.path\")))'. And df -h /srv/tsdb.",
       "Flags: --storage.tsdb.retention.time=1d and/or --storage.tsdb.retention.size=70MB. Keep the existing flags in ARGS, restart prometheus (a reload does not re-read flags).")
SOLUTION="Edit /etc/default/prometheus: ARGS=\"--storage.tsdb.path=/srv/tsdb --storage.tsdb.retention.size=70MB --storage.tsdb.retention.time=1d\"
(keep the path flag!) then systemctl restart prometheus. Verify via /api/v1/status/flags."
setup() {
  mkdisk /srv/tsdb 100 -m 0
  chown prometheus:prometheus /srv/tsdb
  # old blocks that already use part of the volume
  dd if=/dev/urandom of=/srv/tsdb/chunks_head_old bs=1M count=35 status=none; chown prometheus: /srv/tsdb/chunks_head_old
  systemctl start prometheus-node-exporter
  echo 'ARGS="--storage.tsdb.path=/srv/tsdb"' > /etc/default/prometheus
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
  wait_port 9090
}
check() {
  need "prometheus is running" systemctl is-active prometheus
  local f; f=$(curl -s localhost:9090/api/v1/status/flags)
  need "prometheus API answers" bash -c "echo '$f' | jq -e '.status==\"success\"'"
  need "data path is still /srv/tsdb" bash -c "echo '$f' | jq -e '.data[\"storage.tsdb.path\"] | startswith(\"/srv/tsdb\")'"
  need "/srv/tsdb is the dedicated volume" mountpoint -q /srv/tsdb
  local sz tm
  sz=$(echo "$f" | jq -r '.data["storage.tsdb.retention.size"] // "0B"')
  tm=$(echo "$f" | jq -r '.data["storage.tsdb.retention.time"] // ""')
  if python3 - "$sz" "$tm" <<'PY'
import re, sys
sz, tm = sys.argv[1], sys.argv[2]
def size(s):
    m = re.fullmatch(r"(\d+(?:\.\d+)?)\s*([KMGT]?)(?:i?B)?", s.strip(), re.I)
    if not m: return 0
    return float(m.group(1)) * 1024 ** "BKMGT".index(m.group(2).upper() or "B")
def secs(s):
    u = {"ms": .001, "s": 1, "m": 60, "h": 3600, "d": 86400, "w": 604800, "y": 31536000}
    t = 0
    for n, k in re.findall(r"(\d+)(ms|s|m|h|d|w|y)", s): t += int(n) * u[k]
    return t
b = size(sz); t = secs(tm)
ok = (0 < b <= 80 * 1024 ** 2) or (0 < t <= 86400)
sys.exit(0 if ok else 1)
PY
  then ok "retention bounded (size '$sz' / time '${tm:-default}')"; else bad "retention not bounded enough (size '$sz', time '${tm:-default}')"; fi
  local i; for i in $(seq 1 20); do curl -sg 'localhost:9090/api/v1/query?query=up{job="prometheus"}' | jq -e '.data.result[0].value[1]=="1"' >/dev/null 2>&1 && break; sleep 1; done
  need "prometheus still scrapes itself" bash -c "curl -sg 'localhost:9090/api/v1/query?query=up{job=\"prometheus\"}' | jq -e '.data.result[0].value[1]==\"1\"'"
}
solve() {
  echo 'ARGS="--storage.tsdb.path=/srv/tsdb --storage.tsdb.retention.size=70MB --storage.tsdb.retention.time=1d"' > /etc/default/prometheus
  systemctl restart prometheus; wait_port 9090; sleep 2
}
