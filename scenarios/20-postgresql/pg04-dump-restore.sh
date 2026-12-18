ID=pg04; TOPIC=postgresql; LEVEL=medium; TYPE=fix; TIME=25
TITLE="Back up the shop database and restore a copy"
DESC="Before a risky migration you must prove the backup works. Database 'shop'
(owned by role 'shop_owner') is running.

Task:
  1. Take a logical backup of 'shop' in PostgreSQL's custom format and keep it
     at /var/backups/shop.dump.
  2. Restore that backup into a NEW database called 'shop_restore', owned by
     'shop_owner', with all tables and the same row counts and table owners.
Leave the original 'shop' database untouched.

Check: sadcheck"
HINTS=("pg_dump -Fc writes the custom format (needed for pg_restore). Run it as the postgres user; /var/backups belongs to root, so redirect output from the root shell or use -f with a writable path and move it.")
HINTS+=("pg_restore needs an existing empty target database: createdb -O shop_owner shop_restore. Then pg_restore -d shop_restore <file>. Verify with \\dt+ and count(*).")
SOLUTION="runuser -u postgres -- pg_dump -Fc shop > /var/backups/shop.dump
runuser -u postgres -- createdb -O shop_owner shop_restore
runuser -u postgres -- pg_restore -d shop_restore < /var/backups/shop.dump   # or: pg_restore -d shop_restore /var/backups/shop.dump (file must be readable by postgres)
Compare: select count(*) from customers / orders in both databases; pg_restore -l /var/backups/shop.dump lists the contents."
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 60 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  pgup
  psqlp -c "CREATE ROLE shop_owner NOLOGIN" -c "CREATE DATABASE shop OWNER shop_owner"
  psqlp -d shop <<'SQL'
SET ROLE shop_owner;
CREATE TABLE customers(id serial PRIMARY KEY, email text UNIQUE NOT NULL, plan text NOT NULL);
CREATE TABLE orders(id serial PRIMARY KEY, customer_id int REFERENCES customers(id), total numeric(10,2) NOT NULL);
INSERT INTO customers(email, plan) SELECT 'user' || i || '@example.org', (ARRAY['free','pro','team'])[1 + i % 3] FROM generate_series(1, 2000) i;
INSERT INTO orders(customer_id, total) SELECT 1 + (i % 2000), (i % 500) + 0.99 FROM generate_series(1, 5000) i;
SQL
  rm -f /var/backups/shop.dump
}
cnt() { psqlp "$1" -c "select (select count(*) from customers)||'/'||(select count(*) from orders)"; }
check() {
  need "/var/backups/shop.dump is a custom-format dump" bash -c 'head -c5 /var/backups/shop.dump | grep -q PGDMP && pg_restore -l /var/backups/shop.dump | grep -q "TABLE DATA.*customers"'
  need "database shop_restore exists, owned by shop_owner" test "$(psqlp -c "select pg_get_userbyid(datdba) from pg_database where datname='shop_restore'")" = shop_owner
  need "original shop untouched (2000 customers, 5000 orders)" test "$(cnt shop)" = 2000/5000
  need "shop_restore has the same row counts" test "$(cnt shop_restore)" = 2000/5000
  need "tables in shop_restore are owned by shop_owner" test "$(psqlp shop_restore -c "select count(*) from pg_tables where schemaname='public' and tableowner='shop_owner'")" = 2
}
solve() {
  runuser -u postgres -- pg_dump -Fc shop > /var/backups/shop.dump
  chmod 644 /var/backups/shop.dump
  ( cd /tmp && runuser -u postgres -- createdb -O shop_owner shop_restore && runuser -u postgres -- pg_restore -d shop_restore /var/backups/shop.dump )
}
