ID=lb10; TOPIC=linux-bash; LEVEL=medium; TYPE=do; TIME=20
TITLE="Port audit without network tools"
DESC="An auditor wants to know which TCP ports are LISTENING on this server
(IPv4 and IPv6). ss, netstat, lsof, nc and fuser are not available to you,
and you have no sudo.

Task: write every listening TCP port number to /home/admin/mysolution, one per
line, sorted ascending, without duplicates.

Check: sadcheck"
HINTS=("The kernel exposes sockets in /proc/net/tcp and /proc/net/tcp6."
       "State 0A means LISTEN. The local address column is HEXIP:HEXPORT.")
SOLUTION="gawk 'FNR>1 && \$4==\"0A\" {split(\$2,a,\":\"); print strtonum(\"0x\" a[2])}' /proc/net/tcp /proc/net/tcp6 | sort -nu
(or bash: echo \$((16#1F90)) converts hex to decimal)"
setup() {
  cat > /usr/local/bin/listen.py <<'PY'
import socket, sys
fam = socket.AF_INET6 if sys.argv[2] == "6" else socket.AF_INET
s = socket.socket(fam, socket.SOCK_STREAM); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("::1" if fam == socket.AF_INET6 else "127.0.0.1", int(sys.argv[1]))); s.listen(); 
while True: s.accept()[0].close()
PY
  local p i=0
  for p in $(shuf -i 1025-60000 -n 4); do i=$((i+1)); systemd-run --unit=svc$i python3 /usr/local/bin/listen.py $p $([ $i -gt 2 ] && echo 6 || echo 4) >/dev/null; done
  sleep 1.5
  expect "$(ss -Htln | awk '{print $4}' | sed 's/.*://' | sort -nu)"
  chmod 700 /usr/bin/ss /usr/bin/netstat /usr/bin/lsof /usr/bin/nc.openbsd /usr/bin/fuser
  rm -f /etc/sudoers.d/admin
}
check() { check_answer; }
solve() { gawk 'FNR>1 && $4=="0A" {split($2,a,":"); print strtonum("0x" a[2])}' /proc/net/tcp /proc/net/tcp6 | sort -nu > /home/admin/mysolution; }
