ID=pr02; TOPIC=processes; LEVEL=medium; TYPE=fix; TIME=20
TITLE="I killed it, but it came back"
DESC="A CPU-burning process keeps coming back a second after you kill it.

Task: stop it for good, including after a reboot. Find out what restarts it
and what starts it at boot, and remove both.

Check: sadcheck"
HINTS=("Kill it, then look at the new PID's parent: ps -o ppid= -p <pid>, or 'pstree -p'."
       "Something has to start the parent at boot. Check crontabs (crontab -l, /etc/cron.d) for @reboot.")
SOLUTION="'pstree -ps <pid>' shows a bash loop parent that respawns the child. Kill the parent
first (or the whole process group: kill -- -<pgid>), then the child. Persistence: root's
crontab has an @reboot line. Remove it with 'crontab -e' and delete /var/tmp/.x."
setup() {
  mkdir -p /var/tmp/.x
  cat > /var/tmp/.x/upd.sh <<'SH'
#!/bin/bash
while true; do python3 -c "while 1: pass" ; sleep 1; done
SH
  chmod +x /var/tmp/.x/upd.sh
  (crontab -l 2>/dev/null; echo "@reboot /var/tmp/.x/upd.sh >/dev/null 2>&1") | crontab -
  setsid bash -c 'exec -a "[kthreadd-helper]" /bin/bash /var/tmp/.x/upd.sh' >/dev/null 2>&1 </dev/null &
  sleep 0.5
}
check() {
  sleep 2
  need "no CPU burner running" bash -c '! pgrep -f "[w]hile 1: pass"'
  need "respawn loop is gone" bash -c '! pgrep -f "[u]pd.sh"'
  need "no @reboot persistence in root crontab" bash -c '! crontab -l 2>/dev/null | grep -q upd.sh'
}
solve() { pkill -f upd.sh; pkill -f "while 1: pass"; crontab -l | grep -v upd.sh | crontab -; rm -rf /var/tmp/.x; }
