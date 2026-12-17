ID=db03; TOPIC=databases; LEVEL=medium; TYPE=fix; TIME=15
TITLE="database is locked"
DESC="Writes to /var/lib/ledger/ledger.db fail with 'database is locked'. Reads still work.
The ledger-api service must keep running.

Task: make writes possible again, e.g.:
  sqlite3 /var/lib/ledger/ledger.db \"INSERT INTO entries(note) VALUES('test');\"

Check: sadcheck"
HINTS=("Something holds a write lock. Which processes have the file open? fuser -v / lsof"
       "An interactive session or script started a transaction (BEGIN EXCLUSIVE) and never committed.")
SOLUTION="lsof /var/lib/ledger/ledger.db shows ledger-api AND a forgotten 'ledger-migrate' process sitting
in an open EXCLUSIVE transaction. Kill the migration (not the API). The lock is released when it exits."
setup() {
  mkdir -p /var/lib/ledger
  sqlite3 /var/lib/ledger/ledger.db "CREATE TABLE entries(id INTEGER PRIMARY KEY, note TEXT); INSERT INTO entries(note) VALUES('opening balance');"
  cat > /usr/local/bin/ledger-migrate <<'PY'
#!/usr/bin/python3
import sqlite3, time
c=sqlite3.connect("/var/lib/ledger/ledger.db", isolation_level=None)
c.execute("BEGIN EXCLUSIVE"); c.execute("UPDATE entries SET note=note")
time.sleep(10**9)
PY
  cat > /usr/local/bin/ledger-api <<'PY'
#!/usr/bin/python3
import sqlite3, time
c=sqlite3.connect("/var/lib/ledger/ledger.db")
while True: time.sleep(5)
PY
  chmod 755 /usr/local/bin/ledger-*
  systemd-run --unit=ledger-api /usr/local/bin/ledger-api >/dev/null
  setsid /usr/local/bin/ledger-migrate >/dev/null 2>&1 </dev/null &
  sleep 1
}
check() {
  need "writes succeed" sqlite3 -cmd ".timeout 2000" /var/lib/ledger/ledger.db "INSERT INTO entries(note) VALUES('check');"
  need "ledger-api still running" systemctl is-active ledger-api
}
solve() { pkill -f ledger-migrate; sleep 0.5; }
