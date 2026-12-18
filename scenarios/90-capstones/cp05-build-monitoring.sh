ID=cp05; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: build the monitoring that would have paged you"
DESC="After the last outage, the team wants a small, dependency-free monitor named 'sentinel'.
Build it, schedule it, and keep its logs under control.

1. The tool: /usr/local/bin/sentinel (bash or python3, your choice) reads
   /etc/sentinel/sentinel.conf (already written; one check per line, '#' comments):
       service <unit>              -> problem if the unit is not active
       disk <mountpoint> <max%>    -> problem if usage is ABOVE max%
       cert <host:port> <days>     -> problem if the served certificate expires in fewer than <days> days
       http <url>                  -> problem if the response is not 2xx (or no response within 5s)
   For every problem it prints one line AND appends it to /var/log/sentinel/alerts.log:
       <ISO-8601 timestamp> CRIT <kind> <target> <free-text message>
   e.g. 2026-12-18T10:00:00+00:00 CRIT disk /data usage 93% > 80%
   Exit codes: 0 and print 'OK' when everything is fine (append nothing); 2 when any problem was found.
2. Scheduling: sentinel.timer (enabled, active) runs sentinel.service every minute.
3. Log hygiene: /etc/logrotate.d/sentinel rotates /var/log/sentinel/alerts.log weekly,
   keeps 4 rotations, compresses, and doesn't complain if the file is missing.

The checker runs your tool against a healthy system, then breaks a service, fills a disk,
serves a soon-to-expire certificate and makes an endpoint fail, one at a time.
Check: sadcheck"
HINTS=("Start with a loop: while read -r kind a b; do case \$kind in service) ...;; disk) ...;; esac; done < <(grep -v '^#' conf). Keep a 'problems' counter and exit 2 if it's > 0."
       "Building blocks: systemctl is-active -q UNIT; df --output=pcent MOUNT | tail -1 | tr -dc 0-9; echo | openssl s_client -connect HOST:PORT 2>/dev/null | openssl x509 -noout -checkend SECONDS; curl -s -o /dev/null -w '%{http_code}' --max-time 5 URL; date -Is"
       "Timer: OnCalendar=minutely (or *-*-* *:*:00) in sentinel.timer, Type=oneshot in sentinel.service. Note sentinel exits 2 on problems, so the service shows 'failed', which is fine, or use SuccessExitStatus=2.")
SOLUTION="A compact bash implementation:
  #!/bin/bash
  log=/var/log/sentinel/alerts.log; mkdir -p \${log%/*}; n=0
  alert() { line=\"\$(date -Is) CRIT \$*\"; echo \"\$line\"; echo \"\$line\" >> \$log; n=\$((n+1)); }
  while read -r kind a b; do case \$kind in
    service) systemctl is-active -q \"\$a\" || alert service \$a not active;;
    disk) u=\$(df --output=pcent \"\$a\" | tail -1 | tr -dc 0-9); [ \$u -gt \$b ] && alert disk \$a usage \$u% \\> \$b%;;
    cert) echo | timeout 5 openssl s_client -connect \$a 2>/dev/null | openssl x509 -noout -checkend \$((b*86400)) >/dev/null || alert cert \$a expires within \$b days;;
    http) c=\$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 \"\$a\"); [[ \$c == 2?? ]] || alert http \$a status \$c;;
  esac; done < <(grep -Ev '^\\s*(#|\$)' /etc/sentinel/sentinel.conf)
  [ \$n -eq 0 ] && echo OK; [ \$n -eq 0 ] || exit 2
Plus sentinel.service (Type=oneshot, SuccessExitStatus=2), sentinel.timer (OnCalendar=minutely), and a logrotate
stanza: weekly / rotate 4 / compress / missingok / notifempty. This is the same idea as Nagios/Monit checks."
setup() {
  mkdisk /data 50
  mkdir -p /etc/sentinel /root/.sad/certs /etc/nginx/tls
  openssl genrsa -out /etc/nginx/tls/site.key 2048 2>/dev/null
  openssl req -x509 -key /etc/nginx/tls/site.key -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost -out /root/.sad/certs/good.crt 2>/dev/null
  openssl req -x509 -key /etc/nginx/tls/site.key -days 5 -subj /CN=localhost -addext subjectAltName=DNS:localhost -out /root/.sad/certs/soon.crt 2>/dev/null
  cp /root/.sad/certs/good.crt /etc/nginx/tls/site.crt
  printf 'server { listen 443 ssl default_server; ssl_certificate /etc/nginx/tls/site.crt; ssl_certificate_key /etc/nginx/tls/site.key; root /var/www/html; }\n' > /etc/nginx/sites-available/default
  cat > /usr/local/bin/orders-health <<'PY'
#!/usr/bin/python3
import os
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        bad = os.path.exists("/run/orders-unhealthy")
        self.send_response(500 if bad else 200); self.end_headers(); self.wfile.write(b"fail\n" if bad else b"ok\n")
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", 8080), H).serve_forever()
PY
  chmod 755 /usr/local/bin/orders-health
  printf '[Service]\nExecStart=/usr/local/bin/orders-health\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/orders.service
  printf '[Service]\nExecStart=/bin/sleep infinity\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/billing-worker.service
  cat > /etc/sentinel/sentinel.conf <<'C'
# sentinel checks
service nginx
service billing-worker
disk /data 80
cert 127.0.0.1:443 14
http http://127.0.0.1:8080/health
C
  systemctl daemon-reload; systemctl enable --now nginx orders billing-worker 2>/dev/null; wait_port 8080
}
healthy() {
  systemctl start billing-worker; rm -f /data/.sadfill /run/orders-unhealthy
  cp /root/.sad/certs/good.crt /etc/nginx/tls/site.crt; systemctl reload nginx; sleep 0.5
}
check() {
  local S=/usr/local/bin/sentinel L=/var/log/sentinel/alerts.log out rc before
  ISO='[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}'
  run() { out=$(timeout 30 "$S" 2>&1); rc=$?; }
  lines() { cat "$L" 2>/dev/null | wc -l; }

  milestone "1. The tool"
  if [ ! -x "$S" ]; then bad "$S exists and is executable"; else
    healthy
    before=$(lines); run
    need "healthy system: exit 0 and prints OK" bash -c "[ $rc = 0 ] && grep -q OK <<< \"\$1\"" _ "$out"
    need "healthy system: nothing appended to alerts.log" test "$(lines)" = "$before"

    systemctl stop billing-worker; before=$(lines); run
    need "stopped service: exit 2" test "$rc" = 2
    need "stopped service: alert line 'CRIT service billing-worker'" bash -c "tail -n +$((before+1)) $L | grep -qE '^$ISO[^ ]* CRIT service billing-worker( |\$)'"
    need "alert is also printed" bash -c "grep -qE 'CRIT service billing-worker' <<< \"\$1\"" _ "$out"
    healthy

    local avail; avail=$(df -BM --output=avail /data | tail -1 | tr -dc 0-9)
    dd if=/dev/zero of=/data/.sadfill bs=1M count=$((avail - 2)) status=none 2>/dev/null
    before=$(lines); run
    need "full disk: 'CRIT disk /data' alert, exit 2" bash -c "[ $rc = 2 ] && tail -n +$((before+1)) $L | grep -qE '^$ISO[^ ]* CRIT disk /data( |\$)'"
    healthy

    cp /root/.sad/certs/soon.crt /etc/nginx/tls/site.crt; systemctl reload nginx; sleep 0.5
    before=$(lines); run
    need "expiring cert: 'CRIT cert 127.0.0.1:443' alert, exit 2" bash -c "[ $rc = 2 ] && tail -n +$((before+1)) $L | grep -qE '^$ISO[^ ]* CRIT cert 127\.0\.0\.1:443( |\$)'"
    healthy

    touch /run/orders-unhealthy; before=$(lines); run
    need "failing endpoint: 'CRIT http http://127.0.0.1:8080/health' alert, exit 2" bash -c "[ $rc = 2 ] && tail -n +$((before+1)) $L | grep -qE '^$ISO[^ ]* CRIT http http://127\.0\.0\.1:8080/health( |\$)'"
    healthy
    before=$(lines); run
    need "back to healthy: exit 0, nothing appended" bash -c "[ $rc = 0 ] && [ \$(cat $L 2>/dev/null | wc -l) = $before ]"
  fi

  milestone "2. Scheduling"
  need "sentinel.timer enabled and active" bash -c 'systemctl is-enabled sentinel.timer && systemctl is-active sentinel.timer'
  local next; next=$(systemctl show sentinel.timer -p NextElapseUSecRealtime --value 2>/dev/null)
  need "fires at least every minute" bash -c "[ -n '$next' ] && [ \$(( \$(date -d '$next' +%s) - \$(date +%s) )) -le 61 ]"
  need "sentinel.service runs the tool" bash -c 'systemctl cat sentinel.service 2>/dev/null | grep -q "^ExecStart=.*sentinel"'

  milestone "3. Log hygiene"
  local R=/etc/logrotate.d/sentinel
  need "$R valid (logrotate -d without errors)" bash -c "[ -f $R ] && ! logrotate -d $R 2>&1 | grep -q '^error'"
  need "weekly, rotate 4, compress, missingok" bash -c "grep -qw weekly $R && grep -qE '^\s*rotate\s+4\b' $R && grep -qw compress $R && grep -qw missingok $R"
  need "covers /var/log/sentinel/alerts.log" bash -c "grep -q '/var/log/sentinel/' $R"
}
solve() {
  cat > /usr/local/bin/sentinel <<'SH'
#!/bin/bash
log=/var/log/sentinel/alerts.log; mkdir -p "${log%/*}"; n=0
alert() { local line; line="$(date -Is) CRIT $*"; echo "$line"; echo "$line" >> "$log"; n=$((n+1)); }
while read -r kind a b; do
  case $kind in
    service) systemctl is-active -q "$a" || alert service "$a" not active ;;
    disk) u=$(df --output=pcent "$a" | tail -1 | tr -dc 0-9); [ "$u" -gt "$b" ] && alert disk "$a" "usage $u% > $b%" ;;
    cert) echo | timeout 5 openssl s_client -connect "$a" 2>/dev/null | openssl x509 -noout -checkend $((b*86400)) >/dev/null 2>&1 || alert cert "$a" "expires within $b days" ;;
    http) c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$a"); [[ $c == 2?? ]] || alert http "$a" "status $c" ;;
  esac
done < <(grep -Ev '^\s*(#|$)' /etc/sentinel/sentinel.conf)
[ "$n" -eq 0 ] && { echo OK; exit 0; }
exit 2
SH
  chmod 755 /usr/local/bin/sentinel
  printf '[Unit]\nDescription=sentinel checks\n[Service]\nType=oneshot\nExecStart=/usr/local/bin/sentinel\nSuccessExitStatus=2\n' > /etc/systemd/system/sentinel.service
  printf '[Unit]\nDescription=run sentinel every minute\n[Timer]\nOnCalendar=minutely\nAccuracySec=1s\n[Install]\nWantedBy=timers.target\n' > /etc/systemd/system/sentinel.timer
  systemctl daemon-reload; systemctl enable --now sentinel.timer
  printf '/var/log/sentinel/alerts.log {\n    weekly\n    rotate 4\n    compress\n    missingok\n    notifempty\n}\n' > /etc/logrotate.d/sentinel
}
