# SadLabs: free, offline Linux & DevOps troubleshooting labs

**Practice fixing broken Linux servers on your own machine.** SadLabs boots a real
(Docker-based) Debian server, breaks something on purpose, and gives you a shell,
a task and an automatic checker. It has 51 scenarios covering Bash, processes,
disks, permissions, systemd, cron, networking, nginx, databases, Git, security,
and multi-fault production incidents.

Use it to prepare for **DevOps, SRE, Linux sysadmin and platform engineering
interviews**, or to build real troubleshooting muscle. It's free, works offline,
needs no sign-up, and you can reset as many times as you like.

[![CI](https://github.com/rigsutra/sadlabs/actions/workflows/ci.yml/badge.svg)](https://github.com/rigsutra/sadlabs/actions/workflows/ci.yml)
![Scenarios](https://img.shields.io/badge/scenarios-51-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-green)
![Platform](https://img.shields.io/badge/runs%20on-Docker-2496ED)

> SadLabs is an independent open-source project inspired by the idea behind
> [SadServers](https://sadservers.com). It is **not affiliated with or endorsed by
> SadServers**. The scenarios here are original.

![SadLabs progress dashboard](docs/dashboard.png)

## Why SadLabs?

- **Real server behaviour.** systemd runs as PID 1, so services, timers,
  journald, cron, nginx, sshd, redis, iptables and real ext4 loop-mounted disks
  work like on a cloud VM.
- **Automatic checking.** Every scenario has a checker (`sadcheck`) that tells
  you when it's really fixed.
- **Hints, then solutions.** Reveal hints one at a time; every scenario has a
  written explanation and reference commands.
- **Progress tracking.** A local web dashboard shows solved scenarios, topics,
  streaks and hints used.
- **Easy to extend.** A scenario is one small Bash file. Add your own in minutes.

## Quick start

Requirements: Docker (Docker Desktop on macOS/Windows, or Docker Engine on Linux)
and Bash. The ~600 MB image builds automatically on first start.

```bash
git clone https://github.com/rigsutra/sadlabs.git
cd sadlabs
./sad list                 # all scenarios, ✔ = solved
./sad start lb01           # boot a broken server and get a shell
```

Inside the server (your prompt becomes `admin@sadlabs:~$`):

```bash
cat ~/TASK.md              # the task
# ...investigate and fix...
sadcheck                   # ✅ SOLVED or ❌ not yet
exit                       # back to your machine (the server keeps running)
```

Back on your machine:

| Command | What it does |
|---|---|
| `./sad list [topic\|level\|id]` | List scenarios, filter them, or read one |
| `./sad start <id>` | Boot a fresh broken server and open a shell |
| `./sad random` | Start a random unsolved scenario |
| `./sad shell` | Re-enter the running server |
| `./sad check` | Run the checker from outside |
| `./sad hint` | Reveal the next hint |
| `./sad solution` | Explanation + reference commands |
| `./sad reset` | Restart the current scenario from scratch |
| `./sad stop` | Destroy the server |
| `./sad ui` | Open the progress dashboard at http://127.0.0.1:8765 |

## Scenarios

51 scenarios across 11 topics. The full list with every task is in
**[SCENARIOS.md](SCENARIOS.md)**.

| Topic | Scenarios | What you practice |
|---|---|---|
| Linux & Bash | 10 | awk/sort/uniq pipelines, jq on JSON logs, checksums, CRLF "bad interpreter", quoting bugs, globbing without `ls`, ports from `/proc/net/tcp` |
| Processes | 5 | spoofed process names, respawning parents, "address already in use", SIGHUP reloads, zombie processes |
| Storage | 5 | "No space left on device", inode exhaustion, `chattr +i`, broken `/etc/fstab`, files hidden under mount points (df vs du) |
| Users & permissions | 5 | bulk user creation, setgid + default ACLs, sudoers.d pitfalls, directory execute bits, locked/expired accounts |
| systemd & cron | 5 | failing units, timers that never fire, cron.d naming/permissions/`%`, drop-in overrides and start limits, journalctl |
| Networking | 5 | `/etc/hosts` + nsswitch, iptables custom chains, wrong bind address, SSH key auth + StrictModes, finding outbound connections |
| Web servers | 5 | nginx won't start, 403 Forbidden, 502 Bad Gateway, HTTPS/TLS setup, 413 Request Entity Too Large |
| Databases | 3 | Redis won't start, SQL aggregation, SQLite "database is locked" |
| Git | 3 | recover commits with reflog, purge a leaked secret from history, merge conflicts |
| Security | 3 | rogue SUID binaries, malware persistence (cron, systemd, profile.d, SSH keys), permission audit |
| Incidents | 2 | multi-fault outages: 502 chain across DNS/config/systemd, 3 AM disk alert with deleted-open files and logrotate |

Levels: 18 easy, 28 medium, 5 hard.

## How it works

| Piece | Role |
|---|---|
| [`image/Dockerfile`](image/Dockerfile) | Debian 12 + systemd + ops tools. Learner user `admin` with sudo. |
| [`scenarios/<topic>/<id>-<slug>.sh`](scenarios) | One file per scenario: metadata, `setup()`, `check()`, `solve()` |
| [`sad`](sad) | Host CLI: boots the container, runs `setup()`, opens your shell, tracks progress |
| [`image/sadcheck`](image/sadcheck) | Runs the scenario's `check()` as root from inside the server |
| [`ui/`](ui) | Local progress dashboard (Python standard library + one HTML file) |

`setup()` runs as root before you log in, and its output is hidden. When the
answer is a value (an IP, a count, a path), you write it to
`/home/admin/mysolution`. Progress lives in `.state/`, which git ignores.

Some scenarios take away `sudo` or tools like `ls`, `ss`, `find` on purpose.

## Add your own scenario

```bash
ID=xx01; TOPIC=my-topic; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Short title"
DESC="What the learner sees in ~/TASK.md"
HINTS=("first hint" "second hint")
SOLUTION="Explanation shown by ./sad solution"
setup() { ...break something (runs as root)... ; expect "answer, if TYPE=do"; }
check() { need "description" some-command; check_answer; }
solve() { ...reference fix... }
```

Then `./sad selftest xx01` verifies that the check fails after `setup` and
passes after `solve`. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Security note

The practice container runs with `--privileged` (systemd, loop devices and
iptables need it). Only run scenarios from this repo or ones you've read. See
[SECURITY.md](SECURITY.md).

## FAQ

**Is this a free alternative to SadServers?**
It's a free, offline, self-hosted lab in the same spirit: broken servers you fix
against a checker. The scenarios are original, and it isn't affiliated with
SadServers.

**Does it work on macOS, Windows and Linux?**
Yes, anywhere Docker runs Linux containers: Docker Desktop on macOS (Intel and
Apple silicon) and Windows (use WSL2 for Bash), or Docker Engine on Linux.

**Do I need internet access?**
Only to build the image the first time. After that, everything runs offline.

**Is it good for DevOps / SRE interview prep?**
Yes. The scenarios mirror classic interview and on-call problems: full disks,
broken systemd units, nginx 502s, DNS and firewall issues, permissions, cron,
and leaked secrets in Git.

**Can I reset a scenario?**
`./sad reset` rebuilds the server from scratch in a few seconds.

## Roadmap

PostgreSQL/MySQL, Docker-in-Docker, Kubernetes (kind/k3s), Terraform state
drift, Prometheus alerting, and CI pipeline scenarios. Contributions welcome.

## License

[MIT](LICENSE)
