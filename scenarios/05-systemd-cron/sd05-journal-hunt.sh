ID=sd05; TOPIC=systemd-cron; LEVEL=easy; TYPE=do; TIME=10
TITLE="Which service logged the fatal error?"
DESC="Several background services run on this box. One of them logged the message
'FATAL: license expired' at some point and then kept going.

Task: write the name of the systemd unit that logged it (e.g. 'foo.service')
to /home/admin/mysolution.

Check: sadcheck"
HINTS=("journalctl can search: journalctl --grep 'license expired'. Use -o verbose or -o json to see the unit field.")
SOLUTION="journalctl --grep 'license expired' -o verbose | grep _SYSTEMD_UNIT
or: journalctl -g 'license expired' -o json | jq -r ._SYSTEMD_UNIT"
setup() {
  local units=(billing-sync report-gen cache-warmer mailer-queue search-indexer) u bad
  bad=${units[$((RANDOM % 5))]}
  cat > /usr/local/bin/worker <<'SH'
#!/bin/bash
for i in $(seq 1 40); do
  echo "$1: processed batch $i"
  [ "$i" = 23 ] && grep -q expired "/etc/workers/$1.license" && echo "FATAL: license expired"
  sleep 0.05
done
exec sleep infinity
SH
  chmod 755 /usr/local/bin/worker; mkdir -p /etc/workers
  for u in "${units[@]}"; do
    if [ $u = $bad ]; then echo "status=expired" > /etc/workers/$u.license; else echo "status=valid" > /etc/workers/$u.license; fi
    systemd-run --unit=$u /usr/local/bin/worker $u >/dev/null
  done
  expect "$bad.service"; sleep 3
}
check() { check_answer; }
solve() { journalctl -g 'license expired' -o json | jq -r ._SYSTEMD_UNIT | head -1 > /home/admin/mysolution; }
