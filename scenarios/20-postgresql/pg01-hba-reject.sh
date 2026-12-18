ID=pg01; TOPIC=postgresql; LEVEL=easy; TYPE=fix; TIME=15
TITLE="The shop app can't log in to PostgreSQL"
DESC="The shop application connects to PostgreSQL over TCP as role 'shopapp'
(password Sh0p-App-2026, database 'shop') and now gets an authentication error,
although the role and password are fine. The cluster is running.

Task: make this work:
  PGPASSWORD='Sh0p-App-2026' psql -h 127.0.0.1 -U shopapp shop -c 'select 1'
Keep password authentication in place (no 'trust') and leave the rules of
other roles (such as 'reporter') as they are.

Check: sadcheck"
HINTS=("The server message names a line in pg_hba.conf. Where is the file? psql -U postgres -c 'SHOW hba_file' (as the postgres user), or look in /etc/postgresql/15/main/.")
HINTS+=("pg_hba.conf is read top to bottom and the first matching line wins. Find what matches shopapp before the normal rule, fix it, then reload (not restart).")
SOLUTION="/etc/postgresql/15/main/pg_hba.conf has 'host shop shopapp 127.0.0.1/32 reject' above the general
'host all all 127.0.0.1/32 scram-sha-256' rule. Delete that line (or change reject to scram-sha-256),
then: systemctl reload postgresql   (or: pg_ctlcluster 15 main reload).
Test: PGPASSWORD='Sh0p-App-2026' psql -h 127.0.0.1 -U shopapp shop -c 'select 1'"
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 20 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  pgup
  psqlp -c "CREATE ROLE shopapp LOGIN PASSWORD 'Sh0p-App-2026'" -c "CREATE ROLE reporter LOGIN PASSWORD 'Rep0rter-2026'" \
        -c "CREATE DATABASE shop OWNER shopapp"
  psqlp -d shop -c "CREATE TABLE products(id serial PRIMARY KEY, name text); INSERT INTO products(name) VALUES('mug'),('lamp'); GRANT SELECT ON products TO reporter; ALTER TABLE products OWNER TO shopapp"
  local f=/etc/postgresql/15/main/pg_hba.conf
  sed -i '/^host[[:space:]]\+all[[:space:]]\+all[[:space:]]\+127\.0\.0\.1\/32/i\
host    shop            reporter        127.0.0.1/32            scram-sha-256\
host    shop            shopapp         127.0.0.1/32            reject' $f
  pg_ctlcluster 15 main reload; sleep 1
}
check() {
  need "cluster accepts connections" pg_isready -q
  need "shopapp can log in over TCP and query" bash -c "[ \"\$(PGPASSWORD='Sh0p-App-2026' timeout 10 psql -X -qAt -h 127.0.0.1 -U shopapp shop -c 'select 1')\" = 1 ]"
  need "wrong password is still rejected (no trust)" bash -c "! PGPASSWORD='nope' timeout 10 psql -X -qAt -h 127.0.0.1 -U shopapp shop -c 'select 1'"
  need "reporter rule still works" bash -c "[ \"\$(PGPASSWORD='Rep0rter-2026' timeout 10 psql -X -qAt -h 127.0.0.1 -U reporter shop -c 'select count(*) from products')\" = 2 ]"
  need "reporter line still in pg_hba.conf" grep -Eq '^host[[:space:]]+shop[[:space:]]+reporter[[:space:]]+127\.0\.0\.1/32[[:space:]]+scram-sha-256' /etc/postgresql/15/main/pg_hba.conf
}
solve() { sed -i '/shopapp.*reject/d' /etc/postgresql/15/main/pg_hba.conf; pg_ctlcluster 15 main reload; sleep 1; }
