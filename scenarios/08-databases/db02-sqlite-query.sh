ID=db02; TOPIC=databases; LEVEL=easy; TYPE=do; TIME=15
TITLE="SQL: who is our best customer?"
DESC="/home/admin/shop.db is a SQLite database (tables: customers, orders).

Task: find the customer with the highest total of PAID orders (status = 'paid')
placed in 2026. Write their email address to /home/admin/mysolution.

Check: sadcheck"
HINTS=("sqlite3 shop.db '.schema' shows the tables. JOIN orders to customers, filter, GROUP BY, ORDER BY SUM(...) DESC LIMIT 1."
       "Dates are stored as text 'YYYY-MM-DD': strftime('%Y', created_at) = '2026' or created_at LIKE '2026-%'.")
SOLUTION="sqlite3 shop.db \"SELECT c.email FROM orders o JOIN customers c ON c.id=o.customer_id
  WHERE o.status='paid' AND o.created_at LIKE '2026-%' GROUP BY c.id ORDER BY SUM(o.amount) DESC LIMIT 1;\""
setup() {
  python3 - <<'PY'
import sqlite3, random
db=sqlite3.connect("/home/admin/shop.db")
db.executescript("CREATE TABLE customers(id INTEGER PRIMARY KEY, name TEXT, email TEXT);"
                 "CREATE TABLE orders(id INTEGER PRIMARY KEY, customer_id INT, amount REAL, status TEXT, created_at TEXT);")
for i in range(1,201): db.execute("INSERT INTO customers VALUES(?,?,?)",(i,f"Customer {i}",f"c{i}.{random.randint(100,999)}@example.com"))
for _ in range(5000):
    db.execute("INSERT INTO orders(customer_id,amount,status,created_at) VALUES(?,?,?,?)",
      (random.randint(1,200), round(random.uniform(5,500),2), random.choice(["paid","paid","paid","refunded","pending"]),
       f"{random.choice([2025,2026])}-{random.randint(1,12):02d}-{random.randint(1,28):02d}"))
# a decoy: huge 2025 + refunded totals for one customer
d=random.randint(1,200)
for _ in range(30): db.execute("INSERT INTO orders(customer_id,amount,status,created_at) VALUES(?,?,?,?)",(d,900,"refunded","2026-06-01"))
for _ in range(30): db.execute("INSERT INTO orders(customer_id,amount,status,created_at) VALUES(?,?,?,?)",(d,900,"paid","2025-06-01"))
db.commit()
r=db.execute("SELECT c.email FROM orders o JOIN customers c ON c.id=o.customer_id WHERE o.status='paid' AND o.created_at LIKE '2026-%' GROUP BY c.id ORDER BY SUM(o.amount) DESC LIMIT 1").fetchone()[0]
open("/root/.sad/expected","w").write(r+"\n")
PY
  chown admin: /home/admin/shop.db
}
check() { check_answer; }
solve() { sqlite3 shop.db "SELECT c.email FROM orders o JOIN customers c ON c.id=o.customer_id WHERE o.status='paid' AND o.created_at LIKE '2026-%' GROUP BY c.id ORDER BY SUM(o.amount) DESC LIMIT 1;" > mysolution; }
