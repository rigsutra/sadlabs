ID=sd03; TOPIC=systemd-cron; LEVEL=medium; TYPE=fix; TIME=20
TITLE="The nightly backup cron job silently does nothing"
DESC="A cron job should archive /var/lib/appdb into /var/backups/appdb-YYYY-MM-DD.tar.gz.
For testing it was set to run every minute. No archive ever appears, and nobody
sees errors.

Task: make the cron job produce /var/backups/appdb-<today>.tar.gz every minute.
Keep it in /etc/cron.d (not a user crontab).

Check: sadcheck (may wait up to ~65s for cron to fire)"
HINTS=("Cron logs to syslog: grep CRON /var/log/syslog. Is the file even being loaded?"
       "Three things to check: cron.d file names (run-parts naming rules), file permissions/owner, and the '%' character in crontab lines.")
SOLUTION="1) /etc/cron.d/appdb.backup is ignored: cron.d file names may not contain '.'. Rename it to appdb-backup.
2) It is group-writable (664). cron refuses it ('INSECURE MODE'). chmod 644, owned by root.
3) In crontab lines '%' means newline, so escape it: date +\\%F.
The line: * * * * * root tar czf /var/backups/appdb-\$(date +\\%F).tar.gz -C /var/lib appdb"
setup() {
  mkdir -p /var/lib/appdb; for i in 1 2 3; do echo "row $i" > /var/lib/appdb/table$i.dat; done
  echo '* * * * * root tar czf /var/backups/appdb-$(date +%F).tar.gz -C /var/lib appdb' > /etc/cron.d/appdb.backup
  chmod 664 /etc/cron.d/appdb.backup
  systemctl restart cron
}
check() {
  local f=/var/backups/appdb-$(date +%F).tar.gz i
  rm -f "$f"
  echo "  (waiting for cron to run, up to 65s...)"
  for i in $(seq 1 66); do [ -s "$f" ] && break; sleep 1; done
  need "$f was created by cron" test -s "$f"
  need "archive contains appdb/" bash -c "tar tzf $f | grep -q '^appdb/table1.dat'"
  need "job lives in /etc/cron.d" bash -c 'grep -rqs "appdb" /etc/cron.d/'
}
solve() { rm -f /etc/cron.d/appdb.backup; echo '* * * * * root tar czf /var/backups/appdb-$(date +\%F).tar.gz -C /var/lib appdb' > /etc/cron.d/appdb-backup; chmod 644 /etc/cron.d/appdb-backup; }
