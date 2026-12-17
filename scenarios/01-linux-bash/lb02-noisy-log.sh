ID=lb02; TOPIC=linux-bash; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Something keeps writing to /var/log/noisy.log"
DESC="/var/log/noisy.log grows by the second and will fill the disk. Nobody knows
which program writes it, and its process name looks like a kernel thread.

Task: stop whatever is writing to /var/log/noisy.log.
Do NOT delete the log file (the auditors want it).

Check: sadcheck"
HINTS=("Which processes have a file open? Try 'lsof <file>' or 'fuser -v <file>'."
       "The process name is fake (exec -a). Look at its PID in /proc/<pid>/cmdline, then kill it.")
SOLUTION="'sudo lsof /var/log/noisy.log' or 'sudo fuser -v /var/log/noisy.log' shows the PID.
Process names can be spoofed: always confirm with /proc/<pid>/cmdline and /proc/<pid>/exe."
setup() {
  mkdir -p /usr/local/lib/.cache
  cat > /usr/local/lib/.cache/flush.py <<'PY'
import time, random
with open("/var/log/noisy.log", "a") as f:
    while True:
        f.write(f"{time.time():.3f} flush ok blk={random.randint(0,99999)}\n"); f.flush(); time.sleep(0.2)
PY
  setsid bash -c 'exec -a "[kworker/u8:2-flush]" python3 /usr/local/lib/.cache/flush.py' >/dev/null 2>&1 </dev/null &
  sleep 1
}
check() {
  need "/var/log/noisy.log still exists" test -f /var/log/noisy.log
  need "nothing has /var/log/noisy.log open" bash -c '! fuser /var/log/noisy.log'
  local a b; a=$(stat -c %s /var/log/noisy.log 2>/dev/null); sleep 1; b=$(stat -c %s /var/log/noisy.log 2>/dev/null)
  [ "$a" = "$b" ] && ok "log stopped growing" || bad "log is still growing"
}
solve() { kill $(fuser /var/log/noisy.log 2>/dev/null); sleep 0.5; }
