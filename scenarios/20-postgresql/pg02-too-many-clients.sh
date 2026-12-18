ID=pg02; TOPIC=postgresql; LEVEL=medium; TYPE=fix; TIME=25
TITLE="FATAL: sorry, too many clients already"
DESC="The shop app is down: every new connection to PostgreSQL fails with
'sorry, too many clients already'. Something on this server is hogging all the
connection slots and the limit is very low for this workload.

Task: free the slots, stop whatever keeps grabbing them (so it does not come
back), and raise max_connections to a moderate value (at least 30, at most 500).
The new value must be active. New connections as role 'shopapp' (password
Sh0p-App-2026) must work:
  PGPASSWORD='Sh0p-App-2026' psql -h 127.0.0.1 -U shopapp shop -c 'select 1'

Check: sadcheck"
HINTS=("As the postgres user (a reserved slot is kept for superusers): SELECT pid, usename, application_name, state, backend_start FROM pg_stat_activity;")
HINTS+=("Terminating sessions alone is not enough: something reconnects. Find it with systemctl list-units, or ps, and stop it before you restart PostgreSQL.")
HINTS+=("max_connections only changes on restart. Check with SHOW max_connections; afterwards.")
SOLUTION="1) systemctl list-units | grep -i sync -> shop-sync.service (sessions have application_name 'shop-sync'). systemctl stop shop-sync.
2) /etc/postgresql/15/main/postgresql.conf: max_connections = 14 -> e.g. 100.
3) systemctl restart postgresql (or pg_ctlcluster 15 main restart); SHOW max_connections;"
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 20 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  sed -i 's/^#\?max_connections.*/max_connections = 14/' /etc/postgresql/15/main/postgresql.conf
  pgup
  psqlp -c "CREATE ROLE shopapp LOGIN PASSWORD 'Sh0p-App-2026'" -c "CREATE DATABASE shop OWNER shopapp"
  cat > /usr/local/bin/shop-sync-worker <<'SH'
#!/bin/bash
# keeps a pool of connections open and reconnects whenever one is lost
export PGPASSWORD='Sh0p-App-2026' PGAPPNAME=shop-sync
for i in $(seq 1 11); do
  ( while true; do { echo 'select 1;'; sleep 86400; } | psql -X -q -h 127.0.0.1 -U shopapp shop >/dev/null 2>&1; sleep 1; done ) &
  sleep 0.2
done
wait
SH
  chmod 755 /usr/local/bin/shop-sync-worker
  systemd-run --unit=shop-sync /usr/local/bin/shop-sync-worker >/dev/null 2>&1
  for _ in $(seq 1 40); do
    [ "$(psqlp -c "select count(*) from pg_stat_activity where application_name='shop-sync'")" -ge 11 ] && break; sleep 0.5
  done
}
check() {
  need "shop-sync worker stopped" bash -c '! systemctl is-active --quiet shop-sync'
  need "no leaked shop-sync sessions" bash -c "[ \"\$(cd /tmp && runuser -u postgres -- psql -X -qAt -c \"select count(*) from pg_stat_activity where application_name='shop-sync'\")\" = 0 ]"
  need "max_connections is between 30 and 500 (and active)" bash -c 'v=$(cd /tmp && runuser -u postgres -- psql -X -qAt -c "SHOW max_connections"); [ "$v" -ge 30 ] && [ "$v" -le 500 ]'
  need "shopapp can connect" bash -c "[ \"\$(PGPASSWORD='Sh0p-App-2026' timeout 10 psql -X -qAt -h 127.0.0.1 -U shopapp shop -c 'select 1')\" = 1 ]"
}
solve() {
  systemctl stop shop-sync; sleep 1
  sed -i 's/^max_connections.*/max_connections = 100/' /etc/postgresql/15/main/postgresql.conf
  pg_ctlcluster 15 main restart; sleep 2
}
