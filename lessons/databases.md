# Databases: Redis & SQLite

> Why it matters: data stores are the stateful core of a stack; you must be able to bring them back safely, query them, and avoid corrupting what they hold.

## Concepts

### Two very different engines
- **SQLite**: an embedded SQL database stored in a single file, accessed through a library. No server process; concurrency is controlled with file locks.
- **Redis**: an in-memory key-value server on TCP port 6379 (by default bound to 127.0.0.1), with optional persistence to disk.

### SQL essentials (SQLite)
```bash
sqlite3 shop.db '.tables'
sqlite3 shop.db '.schema orders'
sqlite3 -header -column shop.db 'SELECT * FROM customers LIMIT 5;'
```
Aggregate and join:

```sql
SELECT c.email, SUM(o.total) AS spent
FROM orders o JOIN customers c ON c.id = o.customer_id
WHERE o.status = 'paid'
  AND o.created_at >= '2026-01-01' AND o.created_at < '2027-01-01'
GROUP BY c.id
ORDER BY spent DESC
LIMIT 1;
```
Pitfalls: filter in `WHERE` before grouping, use `HAVING` for filters on aggregates, mind date ranges (use half-open ranges), watch for NULLs and for duplicate rows created by joins, and check ties. Look at a few rows and the exact status/date formats before you write the final query. Read-only questions should not modify the DB; `sqlite3 -readonly` enforces this.

### SQLite locking
Writers need an exclusive lock on the database (or on the WAL). `database is locked` (SQLITE_BUSY) means another connection holds a conflicting lock: a long transaction, a process stuck mid-write, or a leftover journal. Readers may still work. Identify holders with `lsof file.db` or `fuser -v file.db`, and check for `-journal`, `-wal`, `-shm` files next to the DB. Remedies: finish or stop the offending client, set a `busy_timeout`, prefer short transactions, enable WAL (`PRAGMA journal_mode=WAL;`). Never delete journal or WAL files blindly; they can hold committed data. Back up with `sqlite3 db ".backup file"`, not `cp`, on a live DB. Stop only the process that really holds the lock, and keep the services that must stay up.

### Redis basics
```bash
redis-cli ping                # PONG
redis-cli set k v; redis-cli get k
redis-cli info persistence
redis-cli config get dir
redis-cli save                # blocking snapshot (BGSAVE is non-blocking)
```
Configuration lives in `/etc/redis/redis.conf`; on Debian the service is `redis-server.service`. Important settings: `bind`, `port`, `dir` (where `dump.rdb` is written; must exist and be writable by user `redis`), `dbfilename`, `save` rules, `appendonly`, `requirepass`.

### Redis persistence
RDB snapshots write a point-in-time `dump.rdb`; AOF logs every write. `SAVE` failing or `MISCONF Redis is configured to save RDB snapshots, but it's currently unable to persist to disk` points to the `dir` path or its permissions, or to a full disk. Check `redis-cli config get dir`, then the directory owner and mode.

### Startup failures
Read `systemctl status redis-server` and `journalctl -u redis-server`; Redis logs the exact config line or path it dislikes. To reproduce a startup failure, run `redis-server /etc/redis/redis.conf` in the foreground as the redis user and read what it prints. Also check the unit files (`systemctl cat redis-server`), because packaged units can mask services or restrict write paths with systemd sandbox options (e.g. `ReadWritePaths=`).

### Safety habits
Take a backup before changing anything stateful. Do not expose Redis on public interfaces without authentication. Verify with a real read/write, not only with "service is active".

### Choosing between them
Use SQLite for local, low-concurrency storage; use Redis for caches, sessions and queues where speed matters more than durability. Either way, know where the data lives on disk and who owns it.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `sqlite3` | SQLite shell | `sqlite3 db.sqlite '.tables'` |
| `.schema` / `.mode` | inspect and format | `sqlite3 -header -column db 'select 1'` |
| `sqlite3 .backup` | safe live copy | `sqlite3 db ".backup b.db"` |
| `lsof` / `fuser` | who has a file open | `fuser -v ledger.db` |
| `redis-cli ping` | liveness | `redis-cli ping` |
| `redis-cli info` | server stats | `redis-cli info server` |
| `redis-cli config get` | read settings | `redis-cli config get dir` |
| `systemctl status` | service state | `systemctl status redis-server` |
| `journalctl -u` | service logs | `journalctl -u redis-server -n 30` |

## Common failure patterns

- Redis service fails at start → bad config line, unreadable/unwritable dir, port in use, unit masked → `journalctl -u redis-server`, `systemctl cat`, `ss -ltnp`.
- `Connection refused` on 6379 → not running or bound elsewhere → `ss -ltn`, `bind` setting.
- `SAVE` fails / MISCONF → data directory missing or not writable by `redis` → `config get dir`, `ls -ld`.
- `database is locked` → another writer or stuck transaction → `lsof`, journal/WAL files, busy timeout.
- Wrong query result → wrong filter (status/year), join duplicates, ties, NULLs → inspect sample rows, break query into steps.
- `no such table` → opened the wrong DB file (relative path) → check the path in use.
- Data lost after restart → no persistence configured → `save`/`appendonly` settings.

## Troubleshooting method

1. Confirm the service or file state (`systemctl status`, `ss -ltn`, `ls -l`).
2. Read the logs; databases usually say exactly what they dislike.
3. Reproduce with the native client (`redis-cli`, `sqlite3`) rather than the app.
4. Find who else uses the resource (`lsof`, `fuser`).
5. Make a backup before any repair of stateful data.
6. Fix, then verify with a write and a read, and check persistence.

## Practice

- `db02` SQL: who is our best customer? — join, filter and aggregate in SQLite
- `db03` database is locked — find out who is blocking a SQLite writer
- `db01` Redis won't start (and the app needs 6379) — bring a service back with working persistence

## Going further

- [SQLite documentation](https://www.sqlite.org/docs.html)
- [SQLite: file locking and concurrency](https://www.sqlite.org/lockingv3.html)
- [SQLite: write-ahead logging](https://www.sqlite.org/wal.html)
- [Redis persistence](https://redis.io/docs/latest/operate/oss_and_stack/management/persistence/)
- [Redis configuration](https://redis.io/docs/latest/operate/oss_and_stack/management/config/)
- [Debian wiki: Redis](https://wiki.debian.org/Redis)
