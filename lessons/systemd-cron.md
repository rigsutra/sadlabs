# systemd, Timers & Cron

> Why it matters: every service, scheduled job and log on a modern Linux host is managed by systemd or cron; knowing how to read their state is the core of on-call work.

## Concepts

### Units
systemd manages *units*: services, timers, sockets, mounts and more. Unit files come from three places, in increasing priority: `/lib/systemd/system` (packages), `/etc/systemd/system` (admin), `/run/systemd/system` (runtime).

```ini
[Unit]
Description=My App
After=network.target

[Service]
User=myapp
ExecStart=/usr/bin/python3 /opt/myapp/app.py
Restart=on-failure

[Install]
WantedBy=multi-user.target
```
`ExecStart` must be an absolute path to an executable. `User=` must exist. `WorkingDirectory=`, `EnvironmentFile=` and `Environment=` supply context. Services run in a minimal environment, not your login shell.

### Lifecycle commands
```bash
systemctl daemon-reload          # after ANY unit file change
systemctl start|stop|restart|reload unit
systemctl enable --now unit      # start now AND at boot
systemctl status unit            # state, main PID, last log lines
systemctl is-enabled unit; systemctl is-active unit
systemctl reset-failed unit      # clear start-limit/failed state
```
"Active" and "enabled" are different: running now vs starting at boot. A unit that crashes too often hits its start limit and is held in `failed` until reset.

### Vendor units: drop-ins
Do not edit files under `/lib/systemd/system`; package upgrades overwrite them. Override with a drop-in:

```bash
systemctl edit myapp.service      # creates /etc/systemd/system/myapp.service.d/override.conf
systemctl cat myapp.service       # shows the merged result with all fragments
```
For list-type settings such as `ExecStart=`, first assign an empty value to reset the list, then give the new one. Environment-related problems are often best fixed with `Environment=` or `EnvironmentFile=` in a drop-in. `systemd-analyze verify unit` checks syntax.

### Timers
A `.timer` unit triggers a `.service` of the same name (or `Unit=`). The timer must be enabled and started, not only the service.

```ini
[Timer]
OnCalendar=*-*-* *:*:00     # every minute
Persistent=true
[Install]
WantedBy=timers.target
```
```bash
systemctl list-timers --all
systemd-analyze calendar "*-*-* *:00/5:00"   # validate a schedule
```
Check both halves: the service must succeed when started by hand (`systemctl start x.service`), and the timer must show a next elapse time.

### The journal
systemd collects logs from all units.
```bash
journalctl -u nginx -n 50 --no-pager
journalctl -p err --since "1 hour ago"
journalctl -f                         # follow
journalctl -g 'FATAL'                 # grep messages
journalctl -o verbose -g 'text'       # shows _SYSTEMD_UNIT and other fields
```
Fields such as `_SYSTEMD_UNIT` identify the source. `journalctl -b` limits to this boot, and `-p` filters by priority.

### cron
cron runs commands on a schedule: `m h dom mon dow command`.
- User crontabs: `crontab -e`. System files in `/etc/crontab` and `/etc/cron.d/*` **have an extra field for the user**.
- Files in `/etc/cron.d` must be owned by root, not writable by others, and have names using only letters, digits, `_` and `-` (no dots), or they are silently ignored.
- cron uses a tiny environment (`PATH=/usr/bin:/bin`) and `sh`, not bash. `%` is special in a crontab line and must be escaped as `\%`.
- Output goes to mail by default, so failures seem silent. Redirect: `>> /var/log/job.log 2>&1`.
- Check it ran with `journalctl -u cron` or `grep CRON /var/log/syslog`.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `systemctl status` | state and recent logs | `systemctl status nginx` |
| `systemctl enable --now` | start + autostart | `systemctl enable --now app` |
| `systemctl daemon-reload` | re-read unit files | `systemctl daemon-reload` |
| `systemctl cat` / `edit` | show / override units | `systemctl edit app` |
| `systemctl list-timers` | scheduled timers | `systemctl list-timers --all` |
| `systemd-analyze verify` | lint unit files | `systemd-analyze verify app.service` |
| `journalctl` | read logs | `journalctl -u app -b` |
| `crontab` | user schedules | `crontab -l` |
| `run-parts --test` | check cron.* dirs | `run-parts --test /etc/cron.hourly` |

## Common failure patterns

- Unit `failed` immediately → bad `ExecStart` path, missing user, wrong permissions, port conflict → `systemctl status`, `journalctl -u`.
- Status `203/EXEC` → the binary cannot be executed (path, shebang, exec bit); `217/USER` → user missing; `200/CHDIR` → bad WorkingDirectory.
- "Start request repeated too quickly" → start limit hit → fix cause then `reset-failed`.
- Edited the unit, nothing changes → forgot `daemon-reload`.
- Service works now but not after reboot → not enabled → `is-enabled`.
- Timer never fires → timer not enabled/started, bad `OnCalendar`, or the service it triggers fails → `list-timers`, run the service manually.
- Cron job does nothing → file ignored (name/perms/missing user field), command needs a full path, `%` unescaped → check syslog for `CRON` lines.
- Cannot find which service logged a message → search the journal with fields, not guesses.

## Troubleshooting method

1. `systemctl status` the unit and read the exit code and last log lines.
2. `journalctl -u <unit>` for the full story; check `-b` for the current boot.
3. `systemctl cat` to see the real merged configuration.
4. Run the `ExecStart` command by hand as the unit's user to reproduce.
5. Fix, then `daemon-reload`, `reset-failed`, `enable --now`.
6. Verify the service answers, and verify `is-enabled`. For scheduled jobs wait for one real run.

## Practice

- `sd05` Which service logged the fatal error? — search the journal effectively
- `sd01` inventory.service won't start — debug a freshly written unit
- `sd02` The health-check timer never fires — work through a timer and its service
- `sd04` Crash loop: payments.service — override a vendor unit the right way
- `sd03` The nightly backup cron job silently does nothing — debug a cron.d job

## Going further

- [systemd.service(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)
- [systemd.timer(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html)
- [systemd.exec(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html)
- [journalctl(1)](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html)
- [cron(8)](https://man7.org/linux/man-pages/man8/cron.8.html) and [crontab(5)](https://man7.org/linux/man-pages/man5/crontab.5.html)
- [Debian Reference: system initialization](https://www.debian.org/doc/manuals/debian-reference/ch03.en.html)
