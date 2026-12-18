# PostgreSQL Operations

> Why it matters: PostgreSQL holds the business data of many production stacks. Most incidents are not exotic: a login rule in the wrong order, connections exhausted, a missing index, a backup nobody ever restored, a data directory with the wrong owner. You need to diagnose these quickly and without losing data.

## Concepts

### Clusters, roles and databases
- A **cluster** is one PostgreSQL server instance: one data directory, one port, many databases. On Debian/Ubuntu, `pg_lsclusters` lists clusters as `<version> <name>` (for example `15 main`), with config in `/etc/postgresql/<ver>/<name>/` and data in `/var/lib/postgresql/<ver>/<name>/`.
- Manage them with `systemctl` (`postgresql`, `postgresql@15-main`) or the Debian wrapper `pg_ctlcluster <ver> <name> start|stop|restart|reload|status`.
- A **role** is a user or a group (`LOGIN` makes it a user). Roles are cluster-wide; databases and objects have owners. The OS user `postgres` is the bootstrap superuser; `runuser -u postgres -- psql` reaches it over the local socket.

### Authentication: pg_hba.conf
- Lines are `type database user address method`. They are read **top to bottom; the first match wins**, and no match means rejection. Order is therefore as important as content.
- Common methods: `scram-sha-256` (password, modern), `md5` (older), `peer` (local socket, OS user must match the role), `trust` (no password: dangerous), `reject`.
- Changes apply on **reload** (`pg_ctlcluster ... reload` or `SELECT pg_reload_conf();`), no restart needed. `SELECT * FROM pg_hba_file_rules;` shows how the file was parsed, including errors.

### Connections
- `max_connections` caps simultaneous sessions; a few slots (`superuser_reserved_connections`) are kept for superusers. Beyond the cap: `FATAL: sorry, too many clients already`.
- Changing `max_connections` needs a **restart**; check the active value with `SHOW max_connections;`. Each session costs memory, so raise it moderately and use a pooler (such as PgBouncer) for large client counts.
- `pg_stat_activity` shows sessions (user, application_name, state, `state_change`). Idle sessions are freed with `pg_terminate_backend(pid)`; a client that reconnects must be stopped at the source.

### Indexes, EXPLAIN and VACUUM
- Without an index a filter reads the whole table (sequential scan). `EXPLAIN` shows the chosen plan, `EXPLAIN (ANALYZE, BUFFERS)` runs the query and reports real time and I/O.
- A B-tree index serves equality and range filters; `CREATE INDEX CONCURRENTLY` avoids blocking writes. Indexes cost disk space and slow writes, so add them for real query patterns.
- The planner relies on statistics gathered by `ANALYZE`. Updates and deletes leave dead rows that `VACUUM` reclaims for reuse; autovacuum does both in the background. `VACUUM FULL` rewrites the table and locks it.

### Backup and restore
- `pg_dump` makes a consistent logical snapshot of **one database** while it is in use. Formats: plain SQL (`-Fp`, restore with `psql`), **custom** (`-Fc`, restore with `pg_restore`, selective, compressed), directory (`-Fd`, allows parallel `-j`).
- `pg_restore -l file` lists a dump's contents. Restore into an existing empty database (`createdb -O owner name`). Object ownership is restored from the dump when you are a superuser; `--no-owner` skips it.
- `pg_dumpall` also covers roles and globals. A backup only counts once a restore has been tested.

### Privileges
- Objects start private to their owner. Reading a table needs `USAGE` on its schema and `SELECT` on the table. `GRANT ... ON ALL TABLES IN SCHEMA s` affects only tables that **exist now**.
- `ALTER DEFAULT PRIVILEGES FOR ROLE creator IN SCHEMA s GRANT ...` covers objects that `creator` makes later, and only those made by that role.
- `PUBLIC` means everyone. Since PostgreSQL 15 ordinary users cannot create objects in schema `public` by default, but an older grant may still allow it: inspect with `\dn+` and `\dp`. Prefer predefined roles such as `pg_read_all_data` only when broad access is intended.

### Logs and the data directory
- Logs: `/var/log/postgresql/postgresql-<ver>-<name>.log` on Debian; `journalctl -u postgresql@15-main` shows start failures from systemd. `pg_lsclusters` prints the log path.
- The data directory must be owned by the `postgres` user and mode `0700` (or `0750`), otherwise the server refuses to start. Never delete files in `pg_wal` by hand: they are the write-ahead log needed for crash recovery. If the WAL filesystem is full, find what else is using the space.
- A bad value in `postgresql.conf` stops startup; the log names the parameter and line. `SELECT name, setting, source, pending_restart FROM pg_settings;` shows what is active.

### Configuration layers
- Main file `postgresql.conf` (plus `conf.d/` includes); later lines override earlier ones. `ALTER SYSTEM` writes `postgresql.auto.conf`, which wins over the main file.
- Parameters have a context: some apply on reload, some (`max_connections`, `shared_buffers`, `listen_addresses`) only on restart. `pg_settings.pending_restart` tells you which.
- Check a file before applying it: a syntax error in `pg_hba.conf` is ignored on reload (the old rules stay) but an error in `postgresql.conf` blocks a restart.

## Command toolkit

| Task | Command |
|---|---|
| List clusters and status | `pg_lsclusters`, `pg_isready` |
| Start/stop/reload a cluster | `pg_ctlcluster 15 main start\|stop\|reload` |
| Superuser shell | `runuser -u postgres -- psql` |
| Connect over TCP | `PGPASSWORD=... psql -h 127.0.0.1 -U role dbname` |
| Databases, tables, roles | `\l`, `\dt+`, `\du`, `\dn+`, `\dp` |
| Active sessions | `SELECT pid, usename, application_name, state FROM pg_stat_activity;` |
| End a session | `SELECT pg_terminate_backend(pid);` |
| Show a setting | `SHOW max_connections;`, `SHOW hba_file;` |
| Reload config | `SELECT pg_reload_conf();` |
| Query plan | `EXPLAIN (ANALYZE, BUFFERS) SELECT ...;` |
| Create index | `CREATE INDEX CONCURRENTLY name ON table(col);` |
| Logical backup | `pg_dump -Fc dbname > file.dump` |
| Inspect/restore | `pg_restore -l file`, `pg_restore -d newdb file` |
| Grants | `GRANT`, `REVOKE`, `ALTER DEFAULT PRIVILEGES` |
| Logs | `tail -f /var/log/postgresql/*.log`, `journalctl -u postgresql@15-main` |

## Common failure patterns
- **`no pg_hba.conf entry` / `password authentication failed`**: a rule is missing, in the wrong order, or the method does not match how the password is stored. Look at the first matching line.
- **`too many clients already`**: leaked or oversized connection pools. Find the owner via `application_name`, fix the client, then tune the limit.
- **A query is suddenly slow**: missing index, stale statistics, or a growing table. Read the plan before changing anything.
- **Restore errors about roles or owners**: roles are global and must exist first; check `-O`/`--no-owner`.
- **`permission denied for table`/`schema`**: missing `USAGE` on the schema, or a grant made before the table existed.
- **Server will not start**: wrong data-directory owner or mode, invalid config value, stale `postmaster.pid`, port in use, full disk. Often several at once: fix one, read the next error.
- **Role can connect locally but not over the network**: `peer` applies to sockets only; TCP lines need `host` and a password method, and `listen_addresses` must allow the interface.
- **`could not write to file ... No space left on device`**: the data or WAL volume is full; free space before restarting, and find out why it grew.

## Troubleshooting method
1. Is the cluster up? `pg_lsclusters`, `pg_isready`, then the log file.
2. Read the exact error. Server-side errors name the file, line or rule responsible.
3. For a start failure: reproduce with `pg_ctlcluster <ver> <name> start`, read the log, fix one thing, retry, repeat.
4. For connection errors: from the client check host, port, user and database; from the server check `pg_hba.conf` order and `pg_stat_activity`.
5. For slowness: `EXPLAIN (ANALYZE)` first, then change one thing, then measure again.
6. Before any risky change: take a `pg_dump` and a copy of the config file.
7. Verify the fix the way the application uses it (TCP, right role), not only as `postgres`.

## Practice
- `pg01`: a role cannot authenticate although its password is right.
- `pg02`: new connections are refused because slots are exhausted.
- `pg03`: a page is slow because of how a table is queried.
- `pg04`: take a backup, then prove it by restoring into a new database.
- `pg05`: give an analyst team exactly the access they need.
- `pg06`: the cluster is down after maintenance and does not come back.

## Going further
- Client authentication and `pg_hba.conf`: https://www.postgresql.org/docs/15/client-authentication.html
- Connections and settings: https://www.postgresql.org/docs/15/runtime-config-connection.html
- Using EXPLAIN: https://www.postgresql.org/docs/15/using-explain.html
- Indexes: https://www.postgresql.org/docs/15/indexes.html
- Routine vacuuming: https://www.postgresql.org/docs/15/routine-vacuuming.html
- Backup and restore (`pg_dump`, `pg_restore`): https://www.postgresql.org/docs/15/backup.html
- Privileges and default privileges: https://www.postgresql.org/docs/15/ddl-priv.html
- Server startup and shutdown: https://www.postgresql.org/docs/15/server-start.html
