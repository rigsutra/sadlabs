ID=pg03; TOPIC=postgresql; LEVEL=medium; TYPE=fix; TIME=20
TITLE="The order lookup takes forever"
DESC="The customer-orders page is slow. Database 'shop' (cluster running) has an
'orders' table with about 500,000 rows. The page runs:

  SELECT * FROM orders WHERE customer_ref = 'C4242';

and it scans the whole table every time.

Task: make this query fast without changing or deleting data. The planner must
use an index for it and it must run in well under 25 ms.

Check: sadcheck"
HINTS=("As postgres: psql shop -c \"EXPLAIN (ANALYZE) SELECT * FROM orders WHERE customer_ref = 'C4242';\" and read the top node. Check \\d orders for existing indexes.")
HINTS+=("An index on the filtered column is what you need. Run ANALYZE afterwards so the planner has fresh statistics.")
SOLUTION="psql shop -c 'CREATE INDEX orders_customer_ref_idx ON orders(customer_ref); ANALYZE orders;'
EXPLAIN (ANALYZE) now shows an Index Scan / Bitmap Index Scan, around a millisecond.
(CREATE INDEX CONCURRENTLY avoids blocking writes on a live table.)"
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 60 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  pgup
  psqlp -c "CREATE DATABASE shop"
  psqlp -d shop <<'SQL'
CREATE TABLE orders(id serial PRIMARY KEY, customer_ref text NOT NULL, status text NOT NULL, total numeric(10,2), created_at timestamptz DEFAULT now(), note text);
INSERT INTO orders(customer_ref, status, total, note)
  SELECT 'C' || (i % 50000), (ARRAY['new','paid','shipped'])[1 + i % 3], (i % 997) / 3.0, repeat(md5(i::text), 3)
  FROM generate_series(1, 500000) i;
CREATE INDEX orders_status_idx ON orders(status);
ANALYZE orders;
SQL
}
check() {
  need "orders still has 500000 rows" bash -c '[ "$(cd /tmp && runuser -u postgres -- psql -X -qAt shop -c "select count(*) from orders")" = 500000 ]'
  local out; out=$(cd /tmp && timeout 30 runuser -u postgres -- psql -X -qAt shop -c "ANALYZE orders" -c "EXPLAIN (ANALYZE) SELECT * FROM orders WHERE customer_ref = 'C4242'" 2>&1)
  if echo "$out" | grep -q 'Index'; then ok "plan uses an index"; else bad "plan uses an index"; fi
  if echo "$out" | grep 'Execution Time' | awk '{exit !($3 < 25)}'; then ok "execution time under 25 ms"; else bad "execution time under 25 ms"; fi
}
solve() { psqlp shop -c "CREATE INDEX orders_customer_ref_idx ON orders(customer_ref)" -c "ANALYZE orders"; }
