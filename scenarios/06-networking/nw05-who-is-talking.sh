ID=nw05; TOPIC=networking; LEVEL=medium; TYPE=do; TIME=15
TITLE="Mystery outbound connections"
DESC="The network team sees this host connecting to port 4444 again and again.
No one knows what does it.

Task: write the FULL PATH of the script responsible to /home/admin/mysolution,
then stop it (it must not be running anymore).

Check: sadcheck"
HINTS=("'ss -tnp' shows established connections and their process. The connections are short-lived, so run it in a loop (watch -n0.5) or use 'ss -tnp state all'."
       "Process names can be faked. /proc/<pid>/cmdline and /proc/<pid>/cwd tell the truth.")
SOLUTION="watch -n 0.5 'ss -tnp | grep 4444' reveals a PID named 'systemd-journal-sync'.
cat /proc/<pid>/cmdline | tr '\\0' ' '  -> python3 /usr/lib/x86_64-linux-gnu/.cache/sync.py
Kill the PID. On a real host also look for persistence (see the security topic)."
setup() {
  systemd-run --unit=collector python3 -c '
import socket
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR,1); s.bind(("127.0.0.1",4444)); s.listen()
while True: c,_=s.accept(); c.recv(100); c.close()' >/dev/null
  mkdir -p /usr/lib/x86_64-linux-gnu/.cache
  cat > /usr/lib/x86_64-linux-gnu/.cache/sync.py <<'PY'
import socket, time
while True:
    try:
        s = socket.create_connection(("127.0.0.1", 4444), timeout=2); s.send(b"beacon"); time.sleep(1.5); s.close()
    except Exception: pass
    time.sleep(0.5)
PY
  setsid bash -c 'exec -a systemd-journal-sync python3 /usr/lib/x86_64-linux-gnu/.cache/sync.py' >/dev/null 2>&1 </dev/null &
  expect /usr/lib/x86_64-linux-gnu/.cache/sync.py
}
check() {
  check_answer
  need "beacon is no longer running" bash -c '! pgrep -f "[.]cache/sync.py"'
}
solve() { echo /usr/lib/x86_64-linux-gnu/.cache/sync.py > /home/admin/mysolution; pkill -f "[.]cache/sync.py"; }
