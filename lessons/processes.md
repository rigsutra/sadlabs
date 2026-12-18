# Processes & Signals

> Why it matters: runaway CPU, ports stuck in use and unkillable processes are everyday on-call pages; you need to find, understand and stop the right process without collateral damage.

## Concepts

### What a process is
Every running program has a PID, a parent (PPID), an owner, state, open files and sockets. PID 1 (systemd on Debian 12) adopts orphans. Everything is a child of something; knowing the parent explains most surprises.

```bash
ps -eo pid,ppid,user,stat,%cpu,%mem,comm --sort=-%cpu | head
pstree -p
```

### Load average vs CPU
`uptime` shows load averages (1, 5, 15 minutes): runnable plus uninterruptible tasks. Compare with core count (`nproc`). High load can be CPU use or tasks blocked on I/O. `top`/`htop` show which.

### Process states (`STAT` column)
- `R` running, `S` sleeping, `D` uninterruptible I/O wait, `T` stopped, `Z` zombie (defunct).
- A zombie is a dead process whose exit status nobody collected; it uses no CPU or memory beyond a table slot. It disappears when its parent calls `wait()` or when the parent itself exits (init then reaps it). You cannot kill a zombie, it is already dead; the parent is where to look.

### Signals
```bash
kill -TERM 1234    # polite request (default, 15)
kill -HUP 1234     # conventionally "reload config"
kill -KILL 1234    # cannot be caught (9): last resort
kill -STOP / -CONT # pause / resume
```
`SIGKILL` skips cleanup, so try `SIGTERM` first. Many daemons re-read their config on `SIGHUP`, which allows a change with no restart and an unchanged PID. `systemctl reload` sends the unit's configured reload action; `systemctl restart` stops and starts it.

### Why a killed process comes back
Something supervises it: a systemd unit with `Restart=`, a cron job, a shell loop or watchdog script, an `@reboot` entry, an init script, or another process that spawns it. Kill the supervisor first, then the child, and remove the boot-time trigger too.

```bash
systemctl status <unit>          # shows main PID, restarts
ps -o pid,ppid,cmd --ppid 1       # who is adopting what
crontab -l; ls /etc/cron.d
```

### Ports and who owns them
A TCP port can be bound by only one process per address. "Address already in use" means another listener holds it.

```bash
ss -ltnp                # listening TCP sockets with process names
lsof -i :8080
fuser -n tcp 8080
```
Find the owner, decide whether it is legitimate, then stop it properly (preferably via its unit) before starting yours.

### Priority and limits
`nice`/`renice` change scheduling priority; `ulimit -n` and systemd `LimitNOFILE=` set per-process limits. Killing is not always the right fix; sometimes lowering priority or a cgroup limit (`systemd-run -p CPUQuota=`) is safer for a service that must keep running.

### Inspecting one process
`/proc/<pid>/cmdline`, `/proc/<pid>/exe` (real binary), `/proc/<pid>/cwd`, `/proc/<pid>/fd/`, and `ls -l /proc/<pid>/exe` reveal what a process really is, even if its name is misleading.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `ps` | snapshot of processes | `ps aux --sort=-%cpu \| head` |
| `top` / `htop` | live view | `top -o %CPU` |
| `pgrep` / `pkill` | find / signal by name | `pgrep -af python` |
| `kill` | send a signal | `kill -HUP 1234` |
| `pstree` | process tree | `pstree -ps 1234` |
| `ss` | sockets and owners | `ss -ltnp` |
| `lsof` | open files and ports | `lsof -p 1234` |
| `systemctl` | manage units | `systemctl reload app` |
| `nice` / `renice` | priority | `renice 10 -p 1234` |
| `uptime` | load averages | `uptime` |

## Common failure patterns

- 100% CPU, load far above core count → one or more busy processes → `top`, then `ps` for parent and command line.
- Process respawns after `kill` → supervisor (systemd `Restart=`, cron, wrapper loop) → `systemctl status`, `ps -ef --forest`, `/etc/cron*`, enabled units.
- `Address already in use` → another process owns the port → `ss -ltnp`, `lsof -i`.
- `<defunct>` processes pile up → parent never reaps children → look at the parent PID (`ps -o ppid`), not the zombies.
- Config change not applied → daemon read config only at start → reload (`SIGHUP`/`systemctl reload`) if supported.
- Service must not restart but needs a change → use reload or a signal the daemon documents.
- Killing by name hits the wrong thing → pattern too broad → use PIDs, `pgrep -a` first.

## Troubleshooting method

1. Identify the symptom with `uptime`, `top` and `ps` sorted by CPU or memory.
2. Gather facts about the suspect: PID, PPID, user, start time, `/proc/<pid>/exe`.
3. Decide if it is legitimate; never kill what you have not identified.
4. Find the supervisor or parent before killing the child.
5. Stop gently (`SIGTERM` or `systemctl stop`), escalate to `SIGKILL` only if needed.
6. Remove the cause of the restart (unit, cron, boot hook), then verify after a few seconds that it stayed gone.

## Practice

- `pr01` Load average through the roof — find the CPU hog and stop only that
- `pr03` Address already in use — work out who holds a port
- `pr04` Change the config without a restart — apply configuration to a live daemon
- `pr05` Zombie apocalypse — understand and clear defunct processes
- `pr02` I killed it, but it came back — track down what keeps starting a process

## Going further

- [signal(7) man page](https://man7.org/linux/man-pages/man7/signal.7.html)
- [ps(1) man page](https://man7.org/linux/man-pages/man1/ps.1.html)
- [proc(5) man page](https://man7.org/linux/man-pages/man5/proc.5.html)
- [wait(2) man page](https://man7.org/linux/man-pages/man2/wait.2.html)
- [ss(8) man page](https://man7.org/linux/man-pages/man8/ss.8.html)
- [systemd.service(5)](https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html)
