ID=fd06; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=10
TITLE="Processes 101: find it, then stop it politely"
DESC="A long-running job called 'report-runner' is running on this server. It cleans up
after itself (writes /tmp/clean-exit) but only if it is asked to stop politely
with SIGTERM. Forcing it with kill -9 (SIGKILL) skips the cleanup and fails the check.

Task:
  1. Find the PID (process ID) of report-runner and write it to /home/admin/mysolution.
  2. Stop the process gracefully with SIGTERM.

Check: sadcheck

Commands that help:
  ps aux             list all processes
  ps aux | grep NAME filter the list (grep may match itself)
  pgrep NAME         print PIDs of processes called NAME
  kill PID           send SIGTERM (the polite default)
  kill -l            list signal names"
HINTS=("pgrep -x report-runner prints the PID. A plain 'kill PID' sends SIGTERM.")
SOLUTION="'pgrep -x report-runner' gives the PID (or read it from 'ps aux'). 'kill PID' sends SIGTERM (15),
which a program can catch and use to clean up. SIGKILL (-9) cannot be caught, so the program gets no
chance to clean up: use it only as a last resort."
setup() {
  rm -f /tmp/clean-exit
  cat > /usr/local/bin/report-runner <<'R'
#!/bin/bash
trap 'touch /tmp/clean-exit; exit 0' TERM
while true; do sleep 1 & wait $!; done
R
  chmod 755 /usr/local/bin/report-runner
  setsid /usr/local/bin/report-runner >/dev/null 2>&1 < /dev/null &
  sleep 1
  expect "$(pgrep -x report-runner | head -1)"
}
check() {
  check_answer
  need "report-runner is no longer running" bash -c '! pgrep -x report-runner'
  need "it exited cleanly (/tmp/clean-exit exists)" test -f /tmp/clean-exit
}
solve() { pid=$(pgrep -x report-runner); echo "$pid" > mysolution; kill "$pid"; sleep 2; }
