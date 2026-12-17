# SadLab: local break-and-fix servers for Linux & DevOps practice

This lab is modelled on [SadServers](https://sadservers.com). Each scenario boots
a fresh Debian 12 server in Docker and deliberately breaks something. You get a
shell, a task, and an automatic checker. Everything runs locally and offline, so
you can reset as often as you like.

The server runs **systemd as PID 1**, so services, timers, journald, cron,
nginx, sshd, redis, iptables and loop-mounted disks behave like a real VM.

## Requirements

- Docker Desktop (or any Docker engine) running
- About 600 MB for the image. It builds automatically on first start.

## Quick start

```bash
./sad list                 # all scenarios, ✔ = solved
./sad list lb01            # read one task (same as ./sad info lb01)
./sad start lb01           # boot a broken server and get a shell
#   ...inside: cat ~/TASK.md, investigate, fix, then:
sadcheck                   # run the checker from inside the server
exit                       # leave; the server keeps running
./sad hint                 # next hint for the current scenario
./sad solution             # explanation + reference commands
./sad reset                # start the same scenario again from scratch
./sad stop                 # destroy the server
./sad random               # pick an unsolved scenario
```

## Progress dashboard

```bash
./sad ui          # opens http://127.0.0.1:8765 in your browser (Ctrl+C to stop)
```

It shows overall progress, per-topic and per-level bars, a 28-day activity grid,
streak, hints used, and "solved without help" (★ = no hint or solution viewed
before solving). Click a scenario to read its task. From there you can start it
in a new Terminal window, reveal the next hint, or show the solution. It refreshes
every 5 seconds, so solving with `sadcheck` shows up on its own. The page only
listens on 127.0.0.1.

Filter the list by topic or level: `./sad list networking`, `./sad list hard`.

## How it works

| Piece | What it does |
|---|---|
| `image/Dockerfile` | Debian 12 + systemd + common ops tools. User `admin` with sudo. |
| `scenarios/<topic>/<id>-<slug>.sh` | One file per scenario: metadata, `setup()`, `check()`, `solve()` |
| `sad` | Host CLI: boots the container, runs `setup()`, opens your shell, tracks progress |
| `sadcheck` (inside the server) | Runs the scenario's `check()` as root |

`setup()` runs as root before you log in, and its output is hidden. Answers that
are values (an IP, a count, a path) go in `/home/admin/mysolution`. Progress is
stored in `.state/progress`.

Some scenarios take away `sudo` or tools like `ls`, `ss`, `find` on purpose.
The checker still works. You could peek at `/root/.sad/scenario.sh` with sudo,
but that spoils the exercise.

## Topics (51 scenarios)

| Topic | IDs | What you practice |
|---|---|---|
| linux-bash | lb01–lb10 | awk/sort/uniq pipelines, jq, checksums, CRLF, quoting bugs, globbing without `ls`, `/proc/net/tcp` |
| processes | pr01–pr05 | spoofed process names, respawning parents, port conflicts, SIGHUP reloads, zombies |
| storage | st01–st05 | full disks, inode exhaustion, `chattr +i`, fstab, files hidden under mount points |
| users-permissions | up01–up05 | bulk user creation, setgid + default ACLs, sudoers.d gotchas, path traversal perms, locked/expired accounts |
| systemd-cron | sd01–sd05 | broken units, timers, cron.d naming/perms/`%`, drop-in overrides + start limits, journalctl |
| networking | nw01–nw05 | nsswitch + /etc/hosts, iptables custom chains, bind address, SSH StrictModes, tracing outbound connections |
| web-servers | ws01–ws05 | `nginx -t`, 403 permissions, 502 upstreams, TLS + redirects, `client_max_body_size` |
| databases | db01–db03 | redis config + data dir ownership, SQL aggregation, SQLite write locks |
| git | gt01–gt03 | reflog recovery, purging a secret from history, merge conflicts |
| security | sc01–sc03 | rogue SUID binaries, multi-layer malware persistence, permission audit |
| incidents | in01–in02 | multi-fault outages: 502 chain, 3 AM disk alert with deleted-open files + logrotate |

## Writing your own scenario

Create `scenarios/<topic>/<id>-<slug>.sh`:

```bash
ID=xx01; TOPIC=my-topic; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Short title"
DESC="What the learner sees in ~/TASK.md"
HINTS=("first hint" "second hint")
SOLUTION="Explanation shown by ./sad solution"
setup() { ...break something (runs as root)... ; expect "answer if TYPE=do"; }
check() { need "description" some-command; check_answer; }
solve() { ...reference fix... }
```

Helpers from `image/lib.sh`: `need`, `ok`, `bad`, `expect`, `check_answer`,
`mkdisk /mount sizeMB` (a real ext4 loop disk), `wait_port`.

Then verify it. `check` must fail after `setup` and pass after `solve`:

```bash
./sad selftest xx01      # or ./sad selftest for everything
```

`selftest` replaces any running practice server. Set `SAD_KEEP=1` to keep the
container afterwards for debugging (`docker exec -it sadlab bash`).

## Ideas for more topics

These need a heavier image or Docker-in-Docker, so they aren't included yet:
PostgreSQL/MySQL (replication, `pg_hba.conf`, slow queries), Docker (image
layers, volumes, networks), Kubernetes with kind/k3s (CrashLoopBackOff,
probes, RBAC), Terraform state drift, Prometheus/Grafana alerting, CI
pipelines.
