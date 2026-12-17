ID=pr05; TOPIC=processes; LEVEL=medium; TYPE=fix; TIME=15
TITLE="Zombie apocalypse"
DESC="'ps' shows a growing pile of <defunct> processes. The on-call wiki says
'kill -9 the zombies', but that does not seem to work.

Task: get rid of all zombie processes. The 'batch-api' service must stay up.

Check: sadcheck"
HINTS=("A zombie has already exited. It only waits for its PARENT to call wait(). You can't kill it."
       "ps -eo pid,ppid,stat,cmd | awk '\$3 ~ /Z/' then look at the PPID.")
SOLUTION="Zombies are reaped by their parent. Find the parent (PPID column) and kill or restart it.
Orphans are adopted by PID 1 (systemd), which reaps them. Here the parent is a stray 'job-spawner',
not batch-api."
setup() {
  systemd-run --unit=batch-api bash -c 'while true; do sleep 5; done' >/dev/null
  cat > /usr/local/bin/job-spawner <<'PY'
#!/usr/bin/python3
import os, time
while True:
    if os.fork() == 0: os._exit(0)
    time.sleep(0.3)
PY
  chmod +x /usr/local/bin/job-spawner
  setsid /usr/local/bin/job-spawner >/dev/null 2>&1 </dev/null &
  sleep 2
}
check() {
  sleep 1
  need "no zombie processes" bash -c '[ -z "$(ps -eo stat= | grep ^Z)" ]'
  need "batch-api still running" systemctl is-active batch-api
}
solve() { pkill -f job-spawner; sleep 1; }
