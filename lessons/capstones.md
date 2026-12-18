# DevOps Capstones

> Why it matters: real work never arrives sorted by topic. A deploy touches users, git, systemd, nginx, TLS and backups at once; an outage mixes disk, DNS and certificates. Capstones train you to combine everything.

## How capstones work

- Each capstone is a **project** with numbered milestones. `sadcheck` runs every check and shows
  `Progress: N/M checks passing`, so you can work milestone by milestone.
- Your **best score** is recorded and shown in `./sad list`, `./sad path` and the dashboard.
- Finishing all capstones earns the **DevOps Engineer** skill.
- Hints are deliberately higher-level than in normal scenarios. Read the task twice.

## Concepts you will combine

| Capstone | Topics you need |
|---|---|
| `cp01` Ship a service from scratch | users & permissions, git, systemd, web servers, TLS, backup, observability |
| `cp02` Push-to-deploy pipeline | git hooks, scripting, atomic releases, rollback, logging |
| `cp03` Harden a server | users, SSH, sudo, iptables, file permissions, services |
| `cp04` On-call shift | incidents, systemd, storage, networking, TLS, databases, sudo, postmortems |
| `cp05` Build monitoring | scripting, systemd timers, TLS, storage, HTTP, logrotate |
| `cp06` Containerize and ship | containers, Compose, volumes and UIDs, secrets, releases and rollback |
| `cp07` Automate the fleet | configuration management, systemd, nginx load balancing, vault, idempotency |
| `cp08` SLO alerting | monitoring, PromQL, recording and alert rules, Alertmanager routing, incident drills |

## A method that works for projects

1. **Read the whole spec first.** List every requirement as a checkbox.
2. **Look before you change.** What already exists? Read app code, configs and unit files.
3. **One milestone at a time.** Make it work, run `sadcheck`, then move on.
4. **Validate before reload.** `nginx -t`, `sshd -t`, `visudo -c`, `systemd-analyze verify`.
5. **Prefer the system's mechanisms.** Drop-ins over editing vendor files, timers over sleep loops,
   atomic renames over copy-in-place.
6. **Make it survive a reboot.** `enable`, not only `start`. Persist configs, not live state.
7. **Write it down.** Runbooks and postmortems are part of the job.

## Common traps

- A service that works when you run it by hand but fails under systemd: different user, environment, working directory.
- `%` in unit files must be written `%%`.
- `ln -sfn` alone isn't atomic. Use a temporary link plus `mv -T`.
- The first matching value wins in `sshd_config.d/*.conf`. Check the effective config with `sshd -T`.
- Setting a DROP policy before adding ACCEPT rules locks you out.
- Debug logging and missing log rotation are the classic way to fill a disk.
- A named volume takes the ownership of the image's directory the first time it is used. A non-root container can't write to a root-owned one.
- Anything `COPY`'d into an image stays in its layers, even if a later step deletes it. Keep secrets out with `.dockerignore` and pass them at runtime.
- `shell`/`command` tasks report `changed` on every run. Prefer modules, or set `creates`/`changed_when`.
- An alert without a route is silent. Test the whole chain: rule, Alertmanager, receiver.

## Practice

- `cp01` Ship a service to production from scratch
- `cp02` Build a git push-to-deploy pipeline with rollback
- `cp03` Harden a server before it goes on the internet
- `cp04` The on-call shift from hell
- `cp05` Build the monitoring that would have paged you
- `cp06` Containerize the app and ship it with Compose
- `cp07` Automate the fleet with Ansible
- `cp08` SLO alerting that pages the right people

## Going further

- [Google SRE book](https://sre.google/sre-book/table-of-contents/)
- [The Twelve-Factor App](https://12factor.net/)
- [systemd.service(5)](https://man7.org/linux/man-pages/man5/systemd.service.5.html)
- [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks)
