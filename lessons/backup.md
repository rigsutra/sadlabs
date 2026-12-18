# Backups and Recovery

> A backup you have never restored is only a hope; knowing how to verify, restore precisely and rotate backups turns it into a plan.

## Concepts

**Backups are defined by restores.** The questions that matter are: what is the recovery point (how much data can you lose), the recovery time (how long to get back), and have you actually tested it. Verify backups regularly, not on the day of the incident.

**Archives with tar.** `tar` bundles files; `-z` compresses with gzip. The paths stored in an archive depend on how it was created: `tar -C /srv app` stores `app/...`, while `tar /srv/app` stores `srv/app/...` (with the leading `/` stripped). List first, then extract; use `-C` to control where members land and name individual members to restore single files.

**Integrity.** A truncated or corrupted archive is silent until you need it. `gzip -t` checks the compression stream, `tar -tzf` walks the archive. Checksums (`sha256sum`) recorded at backup time catch bit rot later. Writing a backup to a temporary name and renaming it when complete avoids half-written files.

**File-level sync with rsync.** `rsync -a` is "archive mode": recursion plus symlinks, permissions, times, group, owner and devices. It does not preserve hard links (`-H`), ACLs (`-A`) or xattrs (`-X`). Ownership can only be preserved when running as root. `--delete` makes the destination an exact mirror; `--exclude` skips patterns; a trailing slash on the source means "the contents of". `--dry-run` (`-n`) shows what would change.

**Database backups.** Copying a live database file can capture an inconsistent state. Use the engine's tools (`sqlite3 .dump` or `.backup`, `mysqldump`, `pg_dump`). A SQL dump is text, so you can restore selectively: load it into a scratch database and copy only the rows you need. Replaying a dump that starts with `DROP TABLE` over a live database destroys data written since.

**Retention and rotation.** Keeping everything fills the disk; keeping too little loses history. A common scheme is grandfather-father-son: the last N daily backups plus one per week or month. Rotation scripts delete data, so make them strict: operate only on the intended file pattern, quote every variable, handle spaces in names, never parse `ls`, and make runs idempotent.

**3-2-1 rule.** Three copies, on two kinds of media, one off-site. A copy on the same disk is not a backup.

## Command toolkit

| Task | Command |
|------|---------|
| Create a compressed archive | `tar -czf out.tar.gz -C /srv app` |
| List archive contents | `tar -tzf out.tar.gz` |
| Extract one member to a place | `tar -xzf a.tar.gz -C /srv app/conf/app.conf` |
| Test a gzip stream | `gzip -t file.gz` |
| Checksums | `sha256sum files > SUMS; sha256sum -c SUMS` |
| Mirror a tree | `rsync -aH --delete SRC/ DEST/` |
| Preview rsync changes | `rsync -aHn --itemize-changes --delete SRC/ DEST/` |
| Exclude a pattern | `rsync -a --exclude='cache/' SRC/ DEST/` |
| Dump a SQLite database | `sqlite3 app.db .dump > app.sql` |
| Load a dump into a scratch DB | `sqlite3 /tmp/scratch.db < app.sql` |
| Copy rows between databases | `ATTACH '/tmp/scratch.db' AS old; INSERT INTO t SELECT * FROM old.t WHERE id NOT IN (SELECT id FROM main.t);` |
| Newest files by mtime (NUL-safe) | `find DIR -maxdepth 1 -type f -printf '%T@ %p\0' \| sort -z -rn` |
| Inspect metadata | `stat -c '%a %U %G %y %h %n' file` |
| Schedule a job | `crontab -e` or a systemd timer |

## Common failure patterns

| Symptom | Likely cause |
|---------|--------------|
| `gzip: unexpected end of file` | Archive truncated: disk full, interrupted job, or a failed transfer |
| Restored file lands in the wrong directory | Archive stores `srv/app/...` or `app/...`; use `tar -t` first and `-C` |
| A whole directory was overwritten on restore | Extracted the full archive instead of naming the member |
| Mirror has owners all set to one user | rsync not run as root, or `-o`/`-g` (or `-a`) missing |
| Linked files use double the space on the mirror | Hard links not preserved: add `-H` |
| Deleted files keep reappearing on the mirror | No `--delete`; excluded paths also need `--delete-excluded` to be removed |
| Everything is copied again on every run | Timestamps not preserved (`-t`), or clocks and timezone issues |
| Restore from dump wiped recent changes | The dump replaced the live table (`DROP TABLE`); restore selectively instead |
| Rotation deleted the wrong files | Parsing `ls`, unquoted variables, or a glob that matched more than intended |
| Backup job silently stopped | Cron environment differs (PATH, user); check job output and exit codes |

## Working method

1. Decide what you are protecting and the recovery point and time you can afford.
2. Back up to a temporary name, verify, then rename into place.
3. Record checksums and sizes so later corruption is detectable.
4. Practice restores into a scratch location before touching production data.
5. Prefer restoring the smallest thing that fixes the problem (one file, some rows).
6. Snapshot the current damaged state before restoring over it; you may need it.
7. Run destructive cleanup scripts against a fixture directory first.
8. Alert on missing or suspiciously small backups, not only on failed jobs.
9. Keep at least one copy off the machine and off the same account.
10. Document the restore procedure where the on-call person will find it.

## Practice

1. `bk01`: Bring back a single file from the right day's backup without disturbing anything else.
2. `bk03`: Find the corrupt archive in a set and replace it with a fresh good one.
3. `bk02`: Build a faithful rsync mirror script that survives changes to the source.
4. `bk04`: Recover deleted database rows while keeping newer data.
5. `bk05`: Write a retention script that is safe on awkward file names.

## Going further

- GNU tar manual: https://www.gnu.org/software/tar/manual/
- rsync manual page: https://download.samba.org/pub/rsync/rsync.1
- SQLite command-line shell (`.dump`, `.backup`): https://www.sqlite.org/cli.html
- SQLite backup API and online backup: https://www.sqlite.org/backup.html
- Bash FAQ on safe file handling: https://mywiki.wooledge.org/BashFAQ/003
- 3-2-1 backup rule overview: https://www.cisa.gov/news-events/news/data-backup-options
