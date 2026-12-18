# Observability: logs, rotation, health checks

> You cannot fix what you cannot see: good logging, bounded storage and a trustworthy health check turn "something is wrong" into "this is wrong, here".

## Concepts

**Logs, metrics, health checks.** Logs say what happened, metrics say how much and how often,
health checks answer one question: is this thing fit to serve? Cheap and honest beats clever.

**The journal and syslog coexist.** `systemd-journald` collects stdout/stderr of services, kernel
messages and syslog calls into a structured, indexed journal. `rsyslog` can receive the same
messages and write classic text files under `/var/log`. Many hosts run both.

**Journal storage.** `Storage=` in `journald.conf` chooses `volatile` (in `/run`, lost at reboot),
`persistent` (in `/var/log/journal`), `auto` (persistent only if that directory exists) or `none`.
`SystemMaxUse=` and friends bound disk use. Config is read from the main file plus
`journald.conf.d/*.conf` drop-ins; later names win.

**Syslog routing.** Messages carry a facility (`auth`, `cron`, `local0`-`local7`...) and a severity
(`emerg` to `debug`). rsyslog evaluates rules top to bottom, and a message that matches several
rules is delivered to all of them unless you `stop`. Include files in `rsyslog.d/` are read in
name order, so ordering matters. Validate with `rsyslogd -N1`.

**Log rotation.** Logs grow forever unless rotated. logrotate renames or copies the file, optionally
compresses old copies, and prunes after `rotate N`. Key trade-off: if the app keeps its file
descriptor open, renaming does not move its output. Either signal the app to reopen
(`postrotate`) or use `copytruncate` (simple, may lose a few lines).
`delaycompress` leaves the newest rotated file uncompressed for one cycle, handy for tools still
reading it. logrotate usually runs daily from a timer or cron; `-d` dry-runs, `-f` forces, and
`-s` picks a separate state file so tests do not disturb the real one.

**Health check design.** Make the script cheap, deterministic and non-destructive. Exit code is
the contract (0 healthy, non-zero not), and a short line of text says which check failed. Test
each failure mode deliberately; a check that has never failed has never been tested.

**Reading logs fast.** Most investigations reduce to: filter, extract a field, group, count, sort.
`grep`, `awk`, `sort | uniq -c | sort -rn` solve the majority.

## Command toolkit

| Task | Command |
|------|---------|
| Follow a service | `journalctl -u <unit> -f`, `journalctl -u <unit> --since "10 min ago"` |
| Filter by priority / boot | `journalctl -p err -b` |
| Journal size / cleanup | `journalctl --disk-usage`, `journalctl --vacuum-size=50M` |
| Effective journald config | `systemd-analyze cat-config systemd/journald.conf` |
| Flush runtime journal to disk | `journalctl --flush` |
| Send a test message | `logger -p local3.info "hello"` |
| Validate rsyslog config | `rsyslogd -N1` |
| Count per minute | `awk '{print substr($1,12,5)}' f \| sort \| uniq -c \| sort -rn \| head` |
| Dry-run rotation | `logrotate -d /etc/logrotate.d/<name>` |
| Force rotation, own state | `logrotate -f -s /tmp/state /etc/logrotate.d/<name>` |
| Disk usage of a path | `df -h /data`, `df --output=pcent /data` |
| Listening ports | `ss -ltnp` |
| Unit state for scripts | `systemctl is-active --quiet <unit>` (use the exit code) |

## Common failure patterns

| Symptom | Likely cause |
|---------|--------------|
| `journalctl` empty after reboot | Storage is `volatile` or `auto` without `/var/log/journal` |
| Journal setting "ignored" | A later drop-in overrides it; read the effective config |
| Message appears in two log files | Rule lacks `stop`, or a catch-all rule also matches |
| Message appears nowhere | Wrong facility/selector, rsyslog not restarted, config syntax error |
| Rotated file grows, new file stays empty | App holds the old descriptor; use `copytruncate` or a reopen signal |
| logrotate "skipping" or "bad file mode" | Config file or directory is group/world-writable, or file is empty with `notifempty` |
| Logs never rotate | No timer/cron trigger, state file stale, or pattern does not match |
| Health check says OK while service is down | Checks the wrong thing (process exists but port closed); test every failure mode |
| Health check flaps | Timeouts too tight, or it depends on a slow external service |
| Disk full of logs but `du` disagrees | Deleted-but-open files; see `lsof +L1` |

## Practice

- ob01: find the minute with the most server errors in a busy application log.
- ob02: make syslog messages from one facility land in their own file, and only there.
- ob03: write a log rotation policy from scratch and prove it works.
- ob04: write a health check script that detects three different failure conditions.
- ob05: make the systemd journal survive reboots without growing unbounded.

## Going further

- journald.conf(5): https://www.freedesktop.org/software/systemd/man/latest/journald.conf.html
- journalctl(1): https://www.freedesktop.org/software/systemd/man/latest/journalctl.html
- rsyslog configuration: https://www.rsyslog.com/doc/configuration/index.html
- rsyslog filter conditions and `stop`: https://www.rsyslog.com/doc/configuration/filters.html
- logrotate(8): https://man7.org/linux/man-pages/man8/logrotate.8.html
- syslog(3) facilities and severities: https://man7.org/linux/man-pages/man3/syslog.3.html
- Google SRE Book, monitoring distributed systems: https://sre.google/sre-book/monitoring-distributed-systems/
- Brendan Gregg, USE Method: https://www.brendangregg.com/usemethod.html
