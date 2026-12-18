ID=pg06; TOPIC=postgresql; LEVEL=hard; TYPE=fix; TIME=35
TITLE="PostgreSQL won't come back after maintenance"
DESC="After a late-night maintenance window the PostgreSQL 15 cluster 'main' is
down and will not start. Database 'shop' holds a 'ledger' table with 1000 rows
that must survive: no re-initialising the cluster, no restoring from scratch.

Task: get the cluster online (pg_lsclusters shows 'online', pg_isready is
happy), with the data intact and able to write. There is more than one problem.

Check: sadcheck"
HINTS=("pg_lsclusters, then pg_ctlcluster 15 main start prints the first error; the real details are in /var/log/postgresql/postgresql-15-main.log. Fix, retry, read the next error.")
HINTS+=("Once it starts, test a write plus pg_switch_wal(). The WAL directory lives on its own small filesystem: df -h /var/lib/postgresql/15/main/pg_wal. Look for files that do not belong there (never delete real WAL segments).")
SOLUTION="1) Data directory: wrong owner/mode. chown postgres:postgres /var/lib/postgresql/15/main; chmod 700 /var/lib/postgresql/15/main
2) /etc/postgresql/15/main/postgresql.conf: invalid 'huge_pages = sometimes' line at the end -> remove it (valid: try/on/off).
3) The pg_wal mount is full because of a stray junk file there (core.trace). Delete that file, not the 0000... segments.
4) pg_ctlcluster 15 main start; psql shop -c 'select count(*) from ledger;'"
pgup() { pg_ctlcluster 15 main start 2>/dev/null; for _ in $(seq 1 60); do pg_isready -q && return 0; sleep 0.3; done; return 1; }
psqlp() { ( cd /tmp && timeout 30 runuser -u postgres -- psql -X -qAt "$@" ); }
setup() {
  local D=/var/lib/postgresql/15/main
  pgup
  psqlp -c "CREATE DATABASE shop"
  psqlp -d shop -c "CREATE TABLE ledger(id serial PRIMARY KEY, note text); INSERT INTO ledger(note) SELECT 'entry ' || i FROM generate_series(1,1000) i" -c "CHECKPOINT"
  pg_ctlcluster 15 main stop
  mv $D/pg_wal /var/tmp/pg_wal.orig
  mkdir $D/pg_wal
  mkdisk $D/pg_wal 40
  cp -a /var/tmp/pg_wal.orig/. $D/pg_wal/
  rm -rf /var/tmp/pg_wal.orig
  chown postgres:postgres $D/pg_wal; chmod 700 $D/pg_wal
  dd if=/dev/zero of=$D/pg_wal/core.trace bs=1M 2>/dev/null; true
  chown root:root $D; chmod 755 $D
  echo 'huge_pages = sometimes' >> /etc/postgresql/15/main/postgresql.conf
  pg_ctlcluster 15 main start >/dev/null 2>&1; true
}
check() {
  need "cluster is online" bash -c 'pg_lsclusters -h | grep -q online && pg_isready -q'
  need "data directory owned by postgres, not group/world accessible" bash -c 'D=/var/lib/postgresql/15/main; [ "$(stat -c %U $D)" = postgres ] && [ "$(( 0$(stat -c %a $D) & 077 ))" = 0 ]'
  need "ledger still has its 1000 rows" bash -c '[ "$(cd /tmp && timeout 20 runuser -u postgres -- psql -X -qAt shop -c "select count(*) from ledger")" = 1000 ]'
  need "WAL filesystem has free space" bash -c '[ "$(df -Pm /var/lib/postgresql/15/main/pg_wal | awk "NR==2{print \$4}")" -ge 10 ]'
  need "writes and WAL switch succeed" psqlp shop -c "insert into ledger(note) values ('check')" -c "select pg_switch_wal()"
}
solve() {
  local D=/var/lib/postgresql/15/main
  chown postgres:postgres $D; chmod 700 $D
  sed -i '/^huge_pages = sometimes/d' /etc/postgresql/15/main/postgresql.conf
  rm -f $D/pg_wal/core.trace
  pg_ctlcluster 15 main start; sleep 2
}
