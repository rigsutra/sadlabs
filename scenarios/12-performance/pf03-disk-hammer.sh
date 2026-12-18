ID=pf03; TOPIC=performance; LEVEL=medium; TYPE=do; TIME=20
TITLE="Who is hammering the disk?"
DESC="Disk latency is awful. Five background jobs run from /opt/jobs/, and exactly
one of them is writing heavily to disk (the rest barely touch it).

Task:
  1. Find the heavy writer and write the full path of its script
     (for example /opt/jobs/foo.py) to /home/admin/mysolution.
  2. Stop that job. The other four jobs must keep running.

Check: sadcheck"
HINTS=("Per-process I/O: 'pidstat -d 2 3' (sysstat), 'iotop' if you have it, or compare write_bytes in /proc/<pid>/io over a few seconds."
       "'cat /proc/<pid>/cmdline | tr \\\\0 \" \"' gives the full command; kill that PID (not the others).")
SOLUTION="pidstat -d 2 3 (kB_wr/s column) or two reads of /proc/<pid>/io (write_bytes) show one python job writing tens of MB/s.
Its script path is in ps -o args= -p <pid>. Write that path to /home/admin/mysolution and kill <pid>."
setup() {
  local names=(ledger-sync thumbnailer audit-spool metrics-flush backup-stage) w n
  w=${names[$((RANDOM % 5))]}
  expect "/opt/jobs/$w.py"
  mkdir -p /opt/jobs
  for n in "${names[@]}"; do
    if [ "$n" = "$w" ]; then
      cat > /opt/jobs/$n.py <<'PY'
import os, time
f = open("/var/tmp/.spool-heavy", "wb"); chunk = b"x" * (1 << 20)
while True:
    f.write(chunk); f.flush(); os.fsync(f.fileno())
    if f.tell() > (64 << 20): f.seek(0)
    time.sleep(0.05)
PY
    else
      cat > /opt/jobs/$n.py <<PY
import os, time
f = open("/var/tmp/.spool-$n", "wb")
while True:
    f.write(b"tick\n"); f.flush(); time.sleep(1)
PY
    fi
    setsid nohup python3 /opt/jobs/$n.py >/dev/null 2>&1 </dev/null &
  done
  sleep 2
}
check() {
  check_answer
  local w; w=$(cat "$SAD/expected")
  need "heavy writer is stopped" bash -c '! pgrep -f "[/]opt/jobs/'"$(basename "$w")"'"'
  need "the other four jobs still run" bash -c '[ "$(pgrep -fc "[p]ython3 /opt/jobs/")" -eq 4 ]'
}
solve() { local w; w=$(cat "$SAD/expected"); cp "$SAD/expected" "$ANSWER"; pkill -f "[/]opt/jobs/$(basename "$w")"; sleep 0.5; }
