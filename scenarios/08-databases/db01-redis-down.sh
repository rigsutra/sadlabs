ID=db01; TOPIC=databases; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Redis won't start (and the app needs 6379)"
DESC="The session cache (redis-server.service) is down after someone 'tidied up'
the server. The app expects Redis on 127.0.0.1:6379 and needs snapshots to work.

Task: make redis-server.service run, answer PONG on port 6379, and make 'SAVE'
succeed.

Check: sadcheck"
HINTS=("journalctl -u redis-server and /var/log/redis/redis-server.log say what it doesn't like."
       "Compare the config (grep -v '^#' /etc/redis/redis.conf | grep -v '^\$') with what the app expects. Who owns the data dir?")
SOLUTION="1) /etc/redis/redis.conf: 'port 6380' -> 'port 6379'.
2) /var/lib/redis was chowned to root:root with mode 700, so the redis user can't write snapshots there.
   chown redis:redis /var/lib/redis; chmod 750 /var/lib/redis.
3) systemctl restart redis-server; redis-cli ping; redis-cli SAVE"
setup() {
  sed -i 's/^port 6379/port 6380/' /etc/redis/redis.conf
  chown root:root /var/lib/redis; chmod 700 /var/lib/redis
  systemctl enable redis-server 2>/dev/null; systemctl restart redis-server 2>/dev/null; true
}
check() {
  need "redis-server active" systemctl is-active redis-server
  need "PONG on 6379" bash -c '[ "$(redis-cli -p 6379 ping)" = PONG ]'
  need "SAVE succeeds" bash -c '[ "$(redis-cli -p 6379 SAVE)" = OK ]'
}
solve() { sed -i 's/^port 6380/port 6379/' /etc/redis/redis.conf; chown redis:redis /var/lib/redis; chmod 750 /var/lib/redis; systemctl restart redis-server; sleep 1; }
