ID=bk04; TOPIC=backup; LEVEL=medium; TYPE=fix; TIME=25
TITLE="Oops, DELETE: restore rows without losing new data"
DESC="Someone ran a DELETE without checking its WHERE clause on the customers table
of /srv/app/orders.db (SQLite). Rows are missing.

Last night's dump is the newest file in /var/backups/db/ (SQL text from
'sqlite3 .dump'). Since that dump, the app has added new customers and updated
some existing rows; that newer data is correct and must survive.

Task: bring back exactly the deleted rows, with the values they had in last
night's dump, keeping everything that changed after the dump.

Check: sadcheck"
HINTS=("Do NOT replay the whole dump into the live DB: it starts with DROP TABLE and would wipe the newer rows. Load the dump into a scratch database first (sqlite3 /tmp/old.db < dump.sql).")
HINTS+=("Then copy over only what is missing: sqlite3 /srv/app/orders.db \"ATTACH '/tmp/old.db' AS old; INSERT INTO customers SELECT * FROM old.customers WHERE id NOT IN (SELECT id FROM main.customers);\"")
SOLUTION="d=\$(ls -t /var/backups/db/*.sql | head -1); sqlite3 /tmp/old.db < \$d
sqlite3 /srv/app/orders.db \"ATTACH '/tmp/old.db' AS old; INSERT INTO customers SELECT * FROM old.customers WHERE id NOT IN (SELECT id FROM main.customers);\"
(Take a copy of the live DB first: cp /srv/app/orders.db /srv/app/orders.db.bak)"
setup() {
  mkdir -p /srv/app /var/backups/db; local db=/srv/app/orders.db b=/var/backups/db
  rm -f $db
  python3 - <<'PY'
import sqlite3, random, subprocess, datetime, os
db = "/srv/app/orders.db"; b = "/var/backups/db"
con = sqlite3.connect(db)
con.execute("CREATE TABLE customers(id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL, plan TEXT NOT NULL, balance INTEGER NOT NULL)")
plans = ["free", "pro", "team", "trial"]
def mk(i, plan=None):
    return (i, f"Customer {i}", f"user{i}@example.org", plan or random.choice(plans), random.randint(0, 99999))
for i in range(1, 46): con.execute("INSERT INTO customers VALUES(?,?,?,?,?)", mk(i))
con.commit()
def dump(n, rows_after):
    d = (datetime.date.today() - datetime.timedelta(days=n)).isoformat()
    out = subprocess.run(["sqlite3", db, ".dump"], capture_output=True, text=True, check=True).stdout
    out = out.replace("BEGIN TRANSACTION;\n", "BEGIN TRANSACTION;\nDROP TABLE IF EXISTS customers;\n", 1)
    open(f"{b}/orders-{d}.sql", "w").write(out)
    t = (datetime.datetime.now() - datetime.timedelta(days=n)).replace(hour=3, minute=0).timestamp()
    os.utime(f"{b}/orders-{d}.sql", (t, t))
dump(3, None)
con.execute("UPDATE customers SET balance = balance + 500")
for i in range(46, 61): con.execute("INSERT INTO customers VALUES(?,?,?,?,?)", mk(i))
con.commit()
dump(1, None)
# after the dump: updates to non-trial rows, new non-trial customers
ids = [r[0] for r in con.execute("SELECT id FROM customers WHERE plan != 'trial'")]
for i in random.sample(ids, 5): con.execute("UPDATE customers SET balance = balance + 1000 WHERE id=?", (i,))
for i in range(61, 69): con.execute("INSERT INTO customers VALUES(?,?,?,?,?)", mk(i, random.choice(["free", "pro", "team"])))
con.commit()
rows = con.execute("SELECT id,name,email,plan,balance FROM customers ORDER BY id").fetchall()
open("/root/.sad/expected_rows", "w").write("".join("|".join(map(str, r)) + "\n" for r in rows))
con.execute("DELETE FROM customers WHERE plan = 'trial'")
con.commit(); con.close()
PY
  chown -R admin: /srv/app
  rm -f "$SAD/expected"
}
check() {
  need "database passes integrity_check" bash -c '[ "$(sqlite3 /srv/app/orders.db "PRAGMA integrity_check")" = ok ]'
  need "customers table is exactly the expected content (restored + newer data kept)" bash -c '[ "$(sqlite3 -separator "|" /srv/app/orders.db "SELECT id,name,email,plan,balance FROM customers ORDER BY id")" = "$(cat /root/.sad/expected_rows | sed "\$!b")" ]'
  need "no trial customer is missing" bash -c '[ "$(sqlite3 /srv/app/orders.db "SELECT count(*) FROM customers")" = "$(wc -l < /root/.sad/expected_rows)" ]'
}
solve() {
  local d; d=$(ls -t /var/backups/db/*.sql | head -1); rm -f /tmp/old.db; sqlite3 /tmp/old.db < "$d"
  sqlite3 /srv/app/orders.db "ATTACH '/tmp/old.db' AS old; INSERT INTO customers SELECT * FROM old.customers WHERE id NOT IN (SELECT id FROM main.customers);"
}
