ID=ob04; TOPIC=observability; LEVEL=medium; TYPE=do; TIME=25
TITLE="Write a health check script"
DESC="Monitoring wants one script to probe this host. web.service should be running
and listening on port 8080, and the data volume /data must not fill up.

Task: create an executable /usr/local/bin/healthcheck that:
  - exits 0 and prints a line containing OK when everything is fine
  - exits 1 and prints a line containing DISK   when /data usage is above 90%
  - exits 1 and prints a line containing SERVICE when web.service is not active
  - exits 1 and prints a line containing PORT   when nothing listens on 8080
When healthy it must not print DISK, SERVICE or PORT. The checker will break
each condition in turn.

Check: sadcheck"
HINTS=("Building blocks: 'df --output=pcent /data', 'systemctl is-active --quiet web', 'ss -ltn' (look for :8080). Collect failures, print them, exit 1 if any."
       "Skeleton: rc=0; check1 || { echo 'DISK ...'; rc=1; } ... ; [ \$rc = 0 ] && echo OK; exit \$rc")
SOLUTION="#!/bin/bash
rc=0
u=\$(df --output=pcent /data | tail -1 | tr -dc 0-9)
[ \"\$u\" -gt 90 ] && { echo \"DISK /data at \${u}%\"; rc=1; }
systemctl is-active --quiet web.service || { echo 'SERVICE web.service not active'; rc=1; }
ss -ltn | grep -q ':8080 ' || { echo 'PORT nothing listens on 8080'; rc=1; }
[ \$rc = 0 ] && echo OK
exit \$rc
Then chmod +x /usr/local/bin/healthcheck."
setup() {
  mkdisk /data 50 -m 0
  mkdir -p /opt/web
  cat > /opt/web/web.py <<'PY'
import socket, signal, time
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 8080)); s.listen(8)
def drop(*a): s.close()
signal.signal(signal.SIGUSR1, drop)
while True:
    try:
        c, _ = s.accept()
        c.recv(1024); c.sendall(b"HTTP/1.0 200 OK\r\nContent-Length: 8\r\n\r\nweb ok\r\n\n"); c.close()
    except OSError:
        time.sleep(3600)
PY
  printf '[Unit]\nDescription=Web app\n[Service]\nExecStart=/usr/bin/python3 /opt/web/web.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/web.service
  systemctl daemon-reload; systemctl enable --now web 2>/dev/null; wait_port 8080
  rm -f /usr/local/bin/healthcheck
}
check() {
  local h=/usr/local/bin/healthcheck out rc
  need "$h exists and is executable" test -x $h
  [ -x $h ] || return
  systemctl restart web; wait_port 8080; rm -f /data/fill
  out=$($h 2>&1); rc=$?
  need "healthy: exit 0 and prints OK" bash -c '[ '$rc' = 0 ] && echo "'"$out"'" | grep -q OK'
  need "healthy: no DISK/SERVICE/PORT in output" bash -c '! echo "'"$out"'" | grep -Eq "DISK|SERVICE|PORT"'
  local sz used want; read -r sz used < <(df -k --output=size,used /data | tail -1)
  want=$(( sz * 93 / 100 - used )); fallocate -l "${want}K" /data/fill
  out=$($h 2>&1); rc=$?; rm -f /data/fill
  need "disk 93%: exit 1 and prints DISK" bash -c '[ '$rc' = 1 ] && echo "'"$out"'" | grep -q DISK'
  systemctl kill -s USR1 web; sleep 0.5
  out=$($h 2>&1); rc=$?
  need "port closed: exit 1 and prints PORT" bash -c '[ '$rc' = 1 ] && echo "'"$out"'" | grep -q PORT'
  systemctl stop web; sleep 0.5
  out=$($h 2>&1); rc=$?
  need "service stopped: exit 1 and prints SERVICE" bash -c '[ '$rc' = 1 ] && echo "'"$out"'" | grep -q SERVICE'
  systemctl start web; wait_port 8080
}
solve() {
  cat > /usr/local/bin/healthcheck <<'S'
#!/bin/bash
rc=0
u=$(df --output=pcent /data | tail -1 | tr -dc 0-9)
[ "$u" -gt 90 ] && { echo "DISK /data at ${u}%"; rc=1; }
systemctl is-active --quiet web.service || { echo "SERVICE web.service not active"; rc=1; }
ss -ltn | grep -q ':8080 ' || { echo "PORT nothing listens on 8080"; rc=1; }
[ $rc = 0 ] && echo OK
exit $rc
S
  chmod +x /usr/local/bin/healthcheck
}
