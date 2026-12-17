ID=st03; TOPIC=storage; LEVEL=medium; TYPE=fix; TIME=10
TITLE="Even root can't edit this file"
DESC="We need to raise max_connections from 100 to 500 in /etc/app/app.conf.
Even with sudo, every editor says 'Operation not permitted'. Permissions look fine.

Task: set max_connections=500 in /etc/app/app.conf (keep the other settings).

Check: sadcheck"
HINTS=("Permissions aren't the only thing on a file. Look at extended attributes: lsattr.")
SOLUTION="lsattr shows the 'i' (immutable) flag. 'chattr -i /etc/app/app.conf', edit, and optionally
'chattr +i' again. Admins use +i to protect critical files, and attackers use it to protect implants."
setup() {
  mkdir -p /etc/app
  printf 'listen=0.0.0.0:8443\nmax_connections=100\nlog_level=info\n' > /etc/app/app.conf
  chmod 644 /etc/app/app.conf; chattr +i /etc/app/app.conf
}
check() {
  need "max_connections=500" grep -qx 'max_connections=500' /etc/app/app.conf
  need "other settings kept" bash -c 'grep -qx "listen=0.0.0.0:8443" /etc/app/app.conf && grep -qx "log_level=info" /etc/app/app.conf'
}
solve() { chattr -i /etc/app/app.conf; sed -i 's/^max_connections=.*/max_connections=500/' /etc/app/app.conf; }
