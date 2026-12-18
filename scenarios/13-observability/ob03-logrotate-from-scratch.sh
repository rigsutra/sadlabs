ID=ob03; TOPIC=observability; LEVEL=medium; TYPE=do; TIME=20
TITLE="logrotate from scratch: /var/log/webapp"
DESC="The web app writes /var/log/webapp/access.log and error.log. It never reopens
its log files, and nobody wrote a rotation policy.

Task: create /etc/logrotate.d/webapp for /var/log/webapp/*.log with:
daily, keep 7 rotations, compress (but delay compression one cycle), ignore
missing files, skip empty files, and copytruncate.
'logrotate -d' must report no errors, and a forced rotation must behave
accordingly.

Check: sadcheck"
HINTS=("man logrotate lists every directive. Dry-run with 'logrotate -d /etc/logrotate.d/webapp'."
       "Test for real with a throwaway state file: 'logrotate -f -s /tmp/st /etc/logrotate.d/webapp', then look at the directory.")
SOLUTION="/etc/logrotate.d/webapp:
/var/log/webapp/*.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
Test: logrotate -d, then logrotate -f -s /tmp/st /etc/logrotate.d/webapp twice (the second run creates the .gz)."
setup() {
  mkdir -p /var/log/webapp
  rm -f /etc/logrotate.d/webapp
  seq 1 2000 | sed 's/^/GET \/ 200 /' > /var/log/webapp/access.log
  seq 1 300 | sed 's/^/error: something /' > /var/log/webapp/error.log
}
ob03_reset() {
  rm -f /var/log/webapp/*.1 /var/log/webapp/*.2* /var/log/webapp/*.gz /tmp/sad-ob03-state
  seq 1 2000 | sed 's/^/GET \/ 200 /' > /var/log/webapp/access.log
  seq 1 300 | sed 's/^/error: something /' > /var/log/webapp/error.log
}
check() {
  local d=/var/log/webapp s=/tmp/sad-ob03-state f=/etc/logrotate.d/webapp
  need "$f exists" test -f $f
  need "logrotate -d reports no errors" bash -c '[ -f '$f' ] && o=$(logrotate -d '$f' 2>&1) && ! echo "$o" | grep -Eqi "^error:"'
  need "daily, rotate 7 in effect" bash -c 'logrotate -d '$f' 2>&1 | grep -q "after 1 days (7 rotations)"'
  for w in missingok notifempty; do need "$w set" grep -Eq "^[[:space:]]*$w" $f; done
  ob03_reset
  local ino; ino=$(stat -c %i $d/access.log)
  logrotate -f -s $s $f >/dev/null 2>&1
  need "first rotation: access.log.1 kept uncompressed (delaycompress)" bash -c '[ -s '$d'/access.log.1 ] && [ ! -e '$d'/access.log.1.gz ]'
  need "copytruncate: access.log truncated, same inode" bash -c '[ ! -s '$d'/access.log ] && [ "$(stat -c %i '$d'/access.log)" = '$ino' ]'
  echo "more" >> $d/access.log; echo "more" >> $d/error.log
  logrotate -f -s $s $f >/dev/null 2>&1
  need "second rotation: previous log compressed to .2.gz" bash -c '[ -s '$d'/access.log.2.gz ] && [ -s '$d'/error.log.2.gz ]'
  ob03_reset
}
solve() { printf '/var/log/webapp/*.log {\n    daily\n    rotate 7\n    compress\n    delaycompress\n    missingok\n    notifempty\n    copytruncate\n}\n' > /etc/logrotate.d/webapp; }
