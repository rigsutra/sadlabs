ID=pg05; TOPIC=postgresql; LEVEL=medium; TYPE=fix; TIME=25
TITLE="A read-only role for the analysts"
DESC="The analytics team needs access to database 'shop' (cluster running; tables
are owned by role 'shop_owner', which also creates all future tables).

Task: create role 'analyst' that can log in with password Rep0rt-2026 and:
  - SELECT from every table in schema public, today and for tables that
    shop_owner creates later (no re-granting needed),
  - NOT INSERT, UPDATE or DELETE, and NOT create tables or other objects.
It must work over TCP: PGPASSWORD='Rep0rt-2026' psql -h 127.0.0.1 -U analyst shop

Check: sadcheck"
HINTS=("GRANT USAGE on the schema first, then GRANT SELECT ON ALL TABLES IN SCHEMA public. That only covers tables that exist right now.")
HINTS+=("Future tables: ALTER DEFAULT PRIVILEGES FOR ROLE <creator> IN SCHEMA public GRANT SELECT ON TABLES TO <role>. Also see who may CREATE in schema public: \\dn+ public (PUBLIC means everyone).")
SOLUTION="As postgres in database shop:
CREATE ROLE analyst LOGIN PASSWORD 'Rep0rt-2026';
GRANT USAGE ON SCHEMA public TO analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO analyst;
ALTER DEFAULT PRIVILEGES FOR ROLE shop_owner IN SCHEMA public GRANT SELECT ON TABLES TO analyst;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;   -- someone had granted it to everyone"
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 30 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  pgup
  psqlp -c "CREATE ROLE shop_owner NOLOGIN" -c "CREATE DATABASE shop OWNER shop_owner"
  psqlp -d shop <<'SQL'
SET ROLE shop_owner;
CREATE TABLE customers(id serial PRIMARY KEY, email text NOT NULL);
CREATE TABLE orders(id serial PRIMARY KEY, customer_id int, total numeric(10,2));
INSERT INTO customers(email) VALUES ('a@example.org'),('b@example.org');
INSERT INTO orders(customer_id,total) VALUES (1,10.5),(2,99.0);
RESET ROLE;
GRANT CREATE ON SCHEMA public TO PUBLIC;
SQL
}
check() {
  local A="PGPASSWORD=Rep0rt-2026 timeout 10 psql -X -qAt -h 127.0.0.1 -U analyst shop"
  psqlp -d shop -c "SET ROLE shop_owner" -c "DROP TABLE IF EXISTS zz_future" >/dev/null 2>&1
  need "analyst can log in over TCP" bash -c "[ \"\$($A -c 'select 1')\" = 1 ]"
  need "analyst is not a superuser" bash -c "[ \"\$(cd /tmp && runuser -u postgres -- psql -X -qAt -c \"select rolsuper or rolcreatedb or rolcreaterole from pg_roles where rolname='analyst'\")\" = f ]"
  need "analyst can SELECT existing tables" bash -c "[ \"\$($A -c 'select (select count(*) from customers)+(select count(*) from orders)')\" = 4 ]"
  need "analyst cannot INSERT" bash -c "! $A -c \"insert into customers(email) values('x')\""
  need "analyst cannot UPDATE" bash -c "! $A -c \"update orders set total=0\""
  need "analyst cannot DELETE" bash -c "! $A -c 'delete from customers'"
  need "analyst cannot CREATE tables" bash -c "! $A -c 'create table zz_mine(i int)'"
  psqlp -d shop -c "CREATE TABLE zz_future(id int)" -c "ALTER TABLE zz_future OWNER TO shop_owner" -c "INSERT INTO zz_future VALUES (1)" >/dev/null 2>&1
  psqlp -d shop -c "DROP TABLE IF EXISTS zz_future" >/dev/null 2>&1
  # create the future table AS shop_owner so default privileges for that role apply
  psqlp -d shop -c "SET ROLE shop_owner; CREATE TABLE zz_future(id int); INSERT INTO zz_future VALUES (1);" >/dev/null 2>&1
  need "analyst can SELECT a table created later by shop_owner" bash -c "[ \"\$($A -c 'select count(*) from zz_future')\" = 1 ]"
  psqlp -d shop -c "DROP TABLE IF EXISTS zz_future" >/dev/null 2>&1
}
solve() {
  psqlp -d shop <<'SQL'
CREATE ROLE analyst LOGIN PASSWORD 'Rep0rt-2026';
GRANT USAGE ON SCHEMA public TO analyst;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO analyst;
ALTER DEFAULT PRIVILEGES FOR ROLE shop_owner IN SCHEMA public GRANT SELECT ON TABLES TO analyst;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
SQL
}
