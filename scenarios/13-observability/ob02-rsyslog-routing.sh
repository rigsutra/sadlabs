ID=ob02; TOPIC=observability; LEVEL=medium; TYPE=fix; TIME=20
TITLE="rsyslog: route payments logs to their own file"
DESC="The payments team logs with syslog facility local3. They want those messages in
/var/log/payments.log and NOT mixed into /var/log/syslog. Someone started a
config in /etc/rsyslog.d/ but it does not work.

Task: make 'logger -p local3.info hello' land in /var/log/payments.log and
only there (not in /var/log/syslog). Other facilities must keep going to
/var/log/syslog as before.

Check: sadcheck"
HINTS=("Look at /etc/rsyslog.d/ and validate with 'rsyslogd -N1'. Remember to restart rsyslog after config changes."
       "Matching a message is not enough: rules keep falling through to later rules. You need to stop processing after writing the file ('& stop' or 'stop'), and the file must be read BEFORE the catch-all rule, or exclude local3 from the catch-all.")
SOLUTION="/etc/rsyslog.d/30-payments.conf matches the wrong facility (local2 instead of local3) and never stops processing,
so messages would also reach the catch-all rule writing /var/log/syslog. Use:
  local3.*    /var/log/payments.log
  & stop
Check with rsyslogd -N1, systemctl restart rsyslog, then logger -p local3.info test."
setup() {
  systemctl enable --now rsyslog 2>/dev/null
  cat > /etc/rsyslog.d/30-payments.conf <<'C'
# payments app logs
local2.*    /var/log/payments.log
C
  systemctl restart rsyslog; sleep 2
}
check() {
  local m="ob02-$RANDOM$RANDOM" o="ob02-other-$RANDOM$RANDOM"
  need "rsyslog config is valid" rsyslogd -N1
  need "rsyslog is running" systemctl is-active rsyslog
  logger -p local3.info "$m"; logger -p local4.info "$o"; sleep 1.5
  need "local3 message is in /var/log/payments.log" grep -q "$m" /var/log/payments.log
  need "local3 message is NOT in /var/log/syslog" bash -c '! grep -q "'"$m"'" /var/log/syslog'
  need "other facilities still reach /var/log/syslog" grep -q "$o" /var/log/syslog
}
solve() { printf 'local3.*    /var/log/payments.log\n& stop\n' > /etc/rsyslog.d/30-payments.conf; systemctl restart rsyslog; sleep 1.5; }
