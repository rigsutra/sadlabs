# Performance: finding and taming resource hogs

> A slow server is rarely "slow": one process, one limit or one resource is saturated, and the skill is finding which one in minutes, not hours.

## Concepts

**The four resources.** Every slowdown is CPU, memory, disk I/O or network. Check each in turn
(think of the USE method: Utilization, Saturation, Errors) before changing anything.

**Load average is demand, not CPU use.** It counts runnable tasks plus tasks in uninterruptible
sleep (state `D`, usually waiting on disk). High load with idle CPUs points at I/O; high load
with busy CPUs points at CPU.

**Memory has several numbers.** RSS is what a process holds in RAM right now. Page cache is
reclaimable and not a leak. `available` in `free` is the number that matters. A leak is RSS (or
cgroup `memory.current`) growing over time and never falling; sample twice to prove it.

**Per-process I/O accounting.** `/proc/<pid>/io` exposes `read_bytes` and `write_bytes` (what hit
the block layer) and `rchar`/`wchar` (all read/write syscalls, including cache). Differences over
a few seconds give a rate.

**Limits come in layers.**
- Kernel: `ulimit`/rlimits per process (open files, processes, memory locks...), soft and hard.
- Logins: `pam_limits` reads `/etc/security/limits.conf` and `limits.d/*.conf`. This affects
  sessions (ssh, su, login), not systemd services.
- Services: systemd sets limits from unit directives (`LimitNOFILE=`, `LimitNPROC=`).
- Cgroups: `MemoryMax=`, `CPUWeight=`, `IOWeight=`, `TasksMax=` constrain a whole service.

**Soft vs hard.** The soft limit is what is enforced; a process may raise it up to the hard limit.
Only root raises the hard limit. In `limits.conf`, type `-` sets both.

**Priority is relative.** `nice` (-20..19) biases the CPU scheduler per process. `CPUWeight=`
(1..10000, default 100) shares CPU between cgroups only under contention. Neither caps usage when
the CPU is otherwise idle; `CPUQuota=` does.

**Never edit vendor units.** Put overrides in `/etc/systemd/system/<unit>.d/*.conf`
(`systemctl edit`) so package upgrades do not erase them.

## Command toolkit

| Task | Command |
|------|---------|
| Overview, sort by CPU/MEM | `top` (then `P`/`M`), `htop` |
| Top processes by RSS | `ps -eo pid,rss,args --sort=-rss \| head` |
| CPU/disk per CPU and device | `mpstat -P ALL 2 3`, `iostat -xz 2 3` |
| Per-process disk I/O | `pidstat -d 2 3`, `cat /proc/<pid>/io` |
| Memory summary | `free -m`, `vmstat 2 5` |
| Process limits | `cat /proc/<pid>/limits`, `ulimit -a` |
| Open file count | `ls /proc/<pid>/fd \| wc -l`, `lsof -p <pid>` |
| Service cgroup usage | `systemd-cgtop`, `systemctl status <unit>` |
| Service properties | `systemctl show <unit> -p MemoryMax -p Nice -p LimitNOFILE` |
| Override a unit | `systemctl edit <unit>`, then `systemctl restart <unit>` |
| Change nice live | `renice -n 19 -p <pid>` |
| Login limits | `su - <user> -c 'ulimit -a'` |
| Trace a failing syscall | `strace -f -e trace=openat -p <pid>` |

## Common failure patterns

| Symptom | Likely cause |
|---------|--------------|
| "Too many open files" / EMFILE in a service log | Unit's `LimitNOFILE=` too low (default soft 1024); fix in a drop-in |
| Same error but only for a logged-in user | `limits.d` entry, or limits not applied for that PAM service |
| `fork: retry: Resource temporarily unavailable` | nproc limit reached, `TasksMax=` hit, or pid limit |
| RSS climbs steadily, never drops | Memory leak; contain with `MemoryMax=` plus `Restart=` until fixed |
| Service killed with no crash message | cgroup OOM kill: check `journalctl -k` and `systemctl status` for "oom-kill" |
| High load, idle CPU, many `D` processes | Disk (or NFS) stalls; look at `iostat -x` and `pidstat -d` |
| Batch job makes the web site slow | CPU contention: lower the batch's `Nice=` and `CPUWeight=` |
| Limit set but not effective | Overridden by a later file, edited the wrong layer, or the process was not restarted |
| `await` high, `%util` near 100 | Device saturated; find the writer before blaming hardware |

## Practice

- pf01: a service dies on startup because it cannot hold enough files open.
- pf02: one of several services slowly eats memory; identify it and put a ceiling on it.
- pf03: disk latency is bad; find the one process responsible and stop it.
- pf04: a CPU-hungry batch job must stop starving the customer-facing site.
- pf05: a CI user cannot fork or open files because of a limits mistake.

## Going further

- systemd.exec (limits, Nice): https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html
- systemd.resource-control (MemoryMax, CPUWeight): https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html
- Brendan Gregg, USE Method: https://www.brendangregg.com/usemethod.html
- Linux Performance (Gregg): https://www.brendangregg.com/linuxperf.html
- proc(5) manual (`/proc/<pid>/io`, `limits`): https://man7.org/linux/man-pages/man5/proc.5.html
- limits.conf(5): https://man7.org/linux/man-pages/man5/limits.conf.5.html
- getrlimit(2): https://man7.org/linux/man-pages/man2/getrlimit.2.html
- Cgroup v2 documentation: https://docs.kernel.org/admin-guide/cgroup-v2.html
