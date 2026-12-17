ID=sd02; TOPIC=systemd-cron; LEVEL=medium; TYPE=fix; TIME=15
TITLE="The health-check timer never fires"
DESC="health.timer should run health.service every minute. health.service
appends a line to /var/log/health.log. The log has stayed empty for days.

Task: make health.service work, and make health.timer active, enabled, and
firing every minute.

Check: sadcheck"
HINTS=("'systemctl list-timers --all', 'systemctl status health.timer', and 'systemd-analyze verify /etc/systemd/system/health.*'."
       "Check the spelling of every key in the timer, and try running the service by hand: systemctl start health.service")
SOLUTION="1) health.timer says 'OnCalender=' (typo): systemd ignores unknown keys with only a warning.
   Use OnCalendar=*-*-* *:*:00  (or *:0/1). 2) The timer was never enabled/started.
3) /usr/local/bin/health.sh isn't executable. chmod +x, daemon-reload, systemctl enable --now health.timer."
setup() {
  printf '#!/bin/bash\necho "$(date -Is) ok load=$(cut -d" " -f1 /proc/loadavg)" >> /var/log/health.log\n' > /usr/local/bin/health.sh
  chmod 644 /usr/local/bin/health.sh; touch /var/log/health.log
  cat > /etc/systemd/system/health.service <<'U'
[Unit]
Description=Health check
[Service]
Type=oneshot
ExecStart=/usr/local/bin/health.sh
U
  cat > /etc/systemd/system/health.timer <<'U'
[Unit]
Description=Run health check every minute
[Timer]
OnCalender=*-*-* *:*:00
AccuracySec=1s
[Install]
WantedBy=timers.target
U
  systemctl daemon-reload
}
check() {
  need "health.service runs successfully" systemctl start health.service
  need "health.timer enabled" systemctl is-enabled health.timer
  need "health.timer active" systemctl is-active health.timer
  local next; next=$(systemctl show health.timer -p NextElapseUSecRealtime --value)
  need "next run is within 61 seconds" bash -c "[ -n '$next' ] && [ \$(( \$(date -d '$next' +%s) - \$(date +%s) )) -le 61 ]"
}
solve() { chmod 755 /usr/local/bin/health.sh; sed -i 's/OnCalender=/OnCalendar=/' /etc/systemd/system/health.timer; systemctl daemon-reload; systemctl enable --now health.timer; }
