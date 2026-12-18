ID=pf02; TOPIC=performance; LEVEL=medium; TYPE=do; TIME=25
TITLE="Memory leak: contain the leaky service"
DESC="Four services run on this box: orders-api, search-indexer, session-cache and
report-gen. One of them leaks memory: its resident memory grows steadily.

Task:
  1. Find the leaking service and write its unit name (for example
     foo.service) to /home/admin/mysolution.
  2. Contain it: give THAT unit a memory ceiling between 64M and 256M with a
     systemd drop-in, and make sure systemd restarts it if it gets killed.
     Do not put limits on the other services.

Check: sadcheck"
HINTS=("Sample RSS twice a few seconds apart: ps -eo pid,rss,args --sort=-rss | head, or watch 'systemctl status' / 'systemd-cgtop'."
       "'systemctl edit <unit>' with [Service] MemoryMax=... and Restart=on-failure (or always). Verify with 'systemctl show <unit> -p MemoryMax -p Restart'.")
SOLUTION="Two samples of ps -eo rss,args --sort=-rss show one python script growing about 3 MB a second.
systemctl edit <unit>   ->   [Service]
                             MemoryMax=200M
                             Restart=on-failure
When the cgroup hits MemoryMax the kernel OOM-kills that service only, and Restart= brings it back.
Write the unit name (e.g. session-cache.service) to /home/admin/mysolution."
setup() {
  local names=(orders-api search-indexer session-cache report-gen) leaker n
  leaker=${names[$((RANDOM % 4))]}
  expect "$leaker.service"
  mkdir -p /opt/svc
  for n in "${names[@]}"; do
    if [ "$n" = "$leaker" ]; then
      cat > /opt/svc/$n.py <<'PY'
import time
held = [b"x" * (20 * 1024 * 1024)]
while True:
    time.sleep(1)
    if len(held) < 100:
        held.append(b"y" * (3 * 1024 * 1024))
PY
    else
      cat > /opt/svc/$n.py <<'PY'
import time
held = b"x" * (15 * 1024 * 1024)
while True:
    time.sleep(1)
PY
    fi
    printf '[Unit]\nDescription=%s\n[Service]\nExecStart=/usr/bin/python3 /opt/svc/%s.py\nRestart=no\n[Install]\nWantedBy=multi-user.target\n' "$n" "$n" > /etc/systemd/system/$n.service
  done
  systemctl daemon-reload
  for n in "${names[@]}"; do systemctl enable --now "$n" 2>/dev/null; done
  sleep 2
}
check() {
  check_answer
  local u; u=$(sed 's/[[:space:]]*$//' "$SAD/expected" | head -1)
  local mm; mm=$(systemctl show -p MemoryMax --value "$u")
  need "$u has MemoryMax between 64M and 256M" bash -c '[[ "'"$mm"'" =~ ^[0-9]+$ ]] && [ "'"$mm"'" -ge 67108864 ] && [ "'"$mm"'" -le 268435456 ]'
  need "$u restarts after being killed (Restart=always or on-failure)" bash -c 'r=$(systemctl show -p Restart --value '"$u"'); [ "$r" = always ] || [ "$r" = on-failure ]'
  need "$u is active" systemctl is-active "$u"
  need "no other service has a memory limit" bash -c 'for n in orders-api search-indexer session-cache report-gen; do [ "$n.service" = "'"$u"'" ] && continue; [ "$(systemctl show -p MemoryMax --value $n.service)" = infinity ] || exit 1; done'
}
solve() {
  local u; u=$(cat "$SAD/expected"); cp "$SAD/expected" "$ANSWER"
  mkdir -p /etc/systemd/system/$u.d; printf '[Service]\nMemoryMax=200M\nRestart=on-failure\n' > /etc/systemd/system/$u.d/override.conf
  systemctl daemon-reload; systemctl restart "$u"; sleep 1
}
