# SadLabs: free, offline Linux & DevOps troubleshooting labs

**Learn Linux and DevOps by fixing broken servers, from your first `ls` to running
production.** SadLabs boots a real (Docker-based) Debian server, breaks something
on purpose, and gives you a shell, a task and an automatic checker.

- **93 hands-on scenarios** across 17 topics, plus 5 multi-milestone **DevOps capstone projects**
- A **learning path** in 7 stages, from beginner to master, with a **lesson for every topic** and a
  **skill badge** for every completed stage
- A local **progress dashboard** that shows your path, skills, streak and hints used

Use it to prepare for **DevOps, SRE, Linux sysadmin and platform engineering
interviews**, or to build real troubleshooting muscle. It's free, works offline,
needs no sign-up, and you can reset as many times as you like.

[![CI](https://github.com/rigsutra/sadlabs/actions/workflows/ci.yml/badge.svg)](https://github.com/rigsutra/sadlabs/actions/workflows/ci.yml)
![Scenarios](https://img.shields.io/badge/scenarios-93-blue)
![Capstones](https://img.shields.io/badge/capstones-5-purple)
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
- **Learn, then practise.** Read a short lesson (`./sad learn <topic>`), then fix real
  breakage. Beginner scenarios are guided; later ones are realistic and terse.
- **Automatic checking.** Every scenario has a checker (`sadcheck`) that tells
  you when it's really fixed. Capstones show milestone-by-milestone progress.
- **Hints, then solutions.** Reveal hints one at a time. Every scenario has a
  written explanation and reference commands.
- **Easy to extend.** A scenario is one small Bash file. Add your own in minutes.

## Quick start

Requirements: Docker (Docker Desktop on macOS/Windows, or Docker Engine on Linux)
and Bash. The ~600 MB image builds automatically on first start.

```bash
git clone https://github.com/rigsutra/sadlabs.git
cd sadlabs
./sad path                 # your learning path: stages, skills, progress
./sad learn foundations    # read the first lesson
./sad next                 # boot the next recommended broken server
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
| `./sad path` | Learning path: stages, skills earned, progress per topic, next step |
| `./sad next` | Start the next recommended scenario on the path |
| `./sad learn [topic\|id]` | Read the lesson for a topic (no argument lists all lessons) |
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

## Learning path: beginner to master

Each stage earns a skill when you have solved every scenario in it.

| Stage | Topics | Skill earned |
|---|---|---|
| 1. Foundations | foundations (guided) | Linux Foundations |
| 2. Linux Core | linux-bash, processes, storage, users-permissions | Linux Administrator |
| 3. Services & Networking | systemd-cron, networking, web-servers, databases | Service Operator |
| 4. Operations | scripting, observability, performance, backup | Operations Engineer |
| 5. Security & Change | tls, security, git | DevSecOps Practitioner |
| 6. Production | incidents | Incident Responder |
| 7. Mastery | capstones | **DevOps Engineer** |

The path is defined in [`curriculum.txt`](curriculum.txt) and the lessons live in [`lessons/`](lessons).

## Scenarios

93 scenarios: 36 easy, 46 medium, 6 hard, 5 master. The full list with every task is in
**[SCENARIOS.md](SCENARIOS.md)**.

| Topic | # | What you practise |
|---|---|---|
| Foundations | 10 | navigating and searching, pipes and redirection, permissions, processes and signals, PATH and environment, tar, editing configs, services |
| Linux & Bash | 10 | awk/sort/uniq pipelines, jq, checksums, CRLF "bad interpreter", quoting bugs, globbing without `ls`, ports from `/proc/net/tcp` |
| Processes | 5 | spoofed process names, respawning parents, "address already in use", SIGHUP reloads, zombies |
| Storage | 5 | "No space left on device", inode exhaustion, `chattr +i`, broken `/etc/fstab`, files hidden under mount points |
| Users & permissions | 5 | bulk user creation, setgid + default ACLs, sudoers.d pitfalls, directory execute bits, locked/expired accounts |
| systemd & cron | 5 | failing units, timers, cron.d naming/permissions/`%`, drop-in overrides and start limits, journalctl |
| Networking | 5 | `/etc/hosts` + nsswitch, iptables chains, bind address, SSH keys + StrictModes, outbound connections |
| Web servers | 5 | nginx won't start, 403, 502, HTTPS + redirects, 413 upload limit |
| Databases | 3 | Redis config, SQL aggregation, SQLite "database is locked" |
| Shell scripting | 7 | write-to-spec tools: log summarizer, idempotent provisioning, retry with backoff, safe scripts, JSON→CSV, Python health checker |
| Observability | 5 | log forensics, rsyslog routing, logrotate, health-check script, persistent journal |
| Performance | 5 | "too many open files", memory limits, disk I/O hogs, nice/CPUWeight, per-user limits |
| Backup & recovery | 5 | restore from dated backups, rsync mirrors, corrupt archives, restore deleted rows, rotation script |
| TLS & certificates | 5 | expired certs, incomplete chains, key mismatch, expiry inventory, running your own CA |
| Security | 3 | rogue SUID binaries, malware persistence, permission audit |
| Git | 3 | reflog recovery, purge a leaked secret, merge conflicts |
| Incidents | 2 | multi-fault outages: 502 chain, 3 AM disk alert |

### DevOps capstones

Projects that combine every topic. `sadcheck` scores each milestone, and your best score is saved.

| ID | Project | Combines |
|---|---|---|
| cp01 | Ship a service to production from scratch | users, git release tags, config permissions, systemd, nginx + TLS, backup timer, logs |
| cp02 | Build a git push-to-deploy pipeline with rollback | git hooks, test gating, atomic symlink releases, pruning, rollback, audit log |
| cp03 | Harden a server before it goes on the internet | SSH, sudo, iptables (tested from a separate network namespace), account and file hygiene |
| cp04 | The on-call shift from hell | crash loop, full disk, DNS, expired cert, DB lock, access request, postmortem |
| cp05 | Build the monitoring that would have paged you | write a checker for services/disks/certs/HTTP, systemd timer, logrotate |

## How it works

| Piece | Role |
|---|---|
| [`image/Dockerfile`](image/Dockerfile) | Debian 12 + systemd + ops tools. Learner user `admin` with sudo. |
| [`scenarios/<topic>/<id>-<slug>.sh`](scenarios) | One file per scenario: metadata, `setup()`, `check()`, `solve()` |
| [`lessons/<topic>.md`](lessons) | One lesson per topic: concepts, command toolkit, failure patterns, method |
| [`curriculum.txt`](curriculum.txt) | Stages, their topics and the skill each one earns |
| [`sad`](sad) | Host CLI: boots the container, runs `setup()`, opens your shell, tracks progress |
| [`image/sadcheck`](image/sadcheck) | Runs the scenario's `check()` as root from inside the server |
| [`ui/`](ui) | Local progress dashboard (Python standard library + one HTML file) |

Progress lives in `.state/`, which git ignores.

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

The practice container runs with `--privileged` (systemd, loop devices, network
namespaces and iptables need it). Only run scenarios from this repo or ones you've
read. See [SECURITY.md](SECURITY.md).

## FAQ

**I'm a complete beginner. Where do I start?**
Run `./sad path`, read `./sad learn foundations`, then `./sad next`. The Foundations
scenarios are guided and list the commands that help.

**What does "DevOps Engineer" mean here?**
It's the skill you earn by finishing the capstones. Those projects make you combine
Linux, systemd, nginx, TLS, git, scripting, security and incident response the way the job does.

**Is this a free alternative to SadServers?**
It's a free, offline, self-hosted lab in the same spirit: broken servers you fix
against a checker. The scenarios are original, and it isn't affiliated with SadServers.

**Does it work on macOS, Windows and Linux?**
Yes, anywhere Docker runs Linux containers: Docker Desktop on macOS (Intel and
Apple silicon) and Windows (use WSL2 for Bash), or Docker Engine on Linux.

**Do I need internet access?**
Only to build the image the first time. After that, everything runs offline.

**Can I reset a scenario?**
`./sad reset` rebuilds the server from scratch in a few seconds.

## Roadmap

PostgreSQL, HAProxy load balancing, Docker-in-Docker, Kubernetes (kind/k3s),
Ansible, and Prometheus scenarios. Contributions welcome.

## License

[MIT](LICENSE)
