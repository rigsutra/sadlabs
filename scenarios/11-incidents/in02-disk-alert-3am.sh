ID=in02; TOPIC=incidents; LEVEL=hard; TYPE=fix; TIME=40
TITLE="3 AM: /var/log/myapp is 97% full"
DESC="Alert: the log volume /var/log/myapp is almost full. myapp.service writes
/var/log/myapp/myapp.log continuously. Someone already tried 'rm myapp.log.1' and
it 'didn't help'. Logrotate is supposed to handle this daily.

Task:
  1. Free space NOW: at least 50 MB available on /var/log/myapp, WITHOUT
     restarting myapp (its PID must stay the same).
  2. Fix log rotation so 'logrotate -f /etc/logrotate.d/myapp' works without
     errors and myapp keeps logging to a fresh myapp.log afterwards.

Check: sadcheck"
HINTS=("Deleted files that are still open keep using space: lsof +L1 /var/log/myapp. Truncate via /proc/<pid>/fd/<n>."
       "Run 'logrotate -d /etc/logrotate.d/myapp' to see why it's skipped. The app never reopens its log, so rotation needs 'copytruncate' (or a postrotate signal).")
SOLUTION="1) lsof +L1 shows myapp still holding a deleted copy of myapp.log (90 MB). ': > /proc/<pid>/fd/<n>' frees it.
2) /etc/logrotate.d/myapp is group/world-writable, so logrotate refuses it ('bad file mode'): chmod 644.
   It also lacks copytruncate, so after a rename the app would keep writing to the rotated file. Add 'copytruncate'.
3) logrotate -f /etc/logrotate.d/myapp, then check that myapp.log keeps growing."
setup() {
  mkdisk /var/log/myapp 128
  cat > /usr/local/bin/myapp-wrapper <<'PY'
#!/usr/bin/python3
import os, time
f = open("/var/log/myapp/myapp.log", "a"); f.write("Y" * 90 * 1024 * 1024); f.flush()
os.remove("/var/log/myapp/myapp.log")
g = open("/var/log/myapp/myapp.log", "a")
while True:
    g.write(time.strftime("%H:%M:%S") + " processed request\n"); g.flush(); time.sleep(0.3)
PY
  chmod 755 /usr/local/bin/myapp-wrapper
  printf '[Service]\nExecStart=/usr/local/bin/myapp-wrapper\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/myapp.service
  systemctl daemon-reload; systemctl enable --now myapp 2>/dev/null; sleep 3
  dd if=/dev/zero of=/var/log/myapp/myapp.log.2.gz bs=1M count=8 status=none
  systemctl show -p MainPID --value myapp > /root/.sad/pid
  printf '/var/log/myapp/myapp.log {\n    daily\n    rotate 3\n    compress\n    missingok\n    notifempty\n}\n' > /etc/logrotate.d/myapp
  chmod 666 /etc/logrotate.d/myapp
}
check() {
  need "myapp not restarted (same PID)" bash -c '[ "$(systemctl show -p MainPID --value myapp)" = "$(cat /root/.sad/pid)" ]'
  need "at least 50 MB free on /var/log/myapp" bash -c '[ $(df -BM --output=avail /var/log/myapp | tail -1 | tr -dc 0-9) -ge 50 ]'
  need "logrotate -f runs without errors" bash -c 'out=$(logrotate -f /etc/logrotate.d/myapp 2>&1); [ -z "$out" ]'
  local a b; sleep 0.2; a=$(stat -c %s /var/log/myapp/myapp.log 2>/dev/null || echo 0); sleep 1.5; b=$(stat -c %s /var/log/myapp/myapp.log 2>/dev/null || echo 0)
  need "myapp.log is still being written after rotation" test "$b" -gt "$a"
}
solve() {
  local pid; pid=$(systemctl show -p MainPID --value myapp)
  for fd in /proc/$pid/fd/*; do readlink "$fd" | grep -q '(deleted)' && : > "$fd"; done
  chmod 644 /etc/logrotate.d/myapp; sed -i 's/    notifempty/    notifempty\n    copytruncate/' /etc/logrotate.d/myapp
}
