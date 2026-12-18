# Incident Response & On-Call

> Why it matters: real outages combine several faults under time pressure; a calm, structured method beats guessing, and good habits shorten downtime.

## Concepts

### Incident mindset
Your first goal is to restore service, not to find the perfect root cause. Stabilise, then investigate. Follow the lifecycle used in the SRE world: detect, triage, mitigate, resolve, then write a blameless postmortem. Keep a running timeline of what you observe and change.

### Work down the stack
Request path for a typical web service: DNS, network, reverse proxy, application, database/storage. Test each hop in order and from the outside in:

```bash
curl -sv http://localhost/ -o /dev/null       # what does the user see
systemctl --failed                             # what is broken
systemctl status nginx myapp                   # state of each hop
ss -ltnp                                       # what listens where
journalctl -u nginx -u myapp -n 50 --no-pager  # why
df -h; df -i; free -m; uptime                  # resources
```

### Several faults at once
When a task says "several things are wrong", fixing the first error often reveals the next one. After each fix, retest from the outermost point (the user's request). Do not assume one cause; also check that the fix will survive a **reboot** (enabled units, persistent config, not just a running process).

### Reading config instead of guessing
Compare what each component expects with what the other provides: hostnames, ports, sockets, file paths, users. Proxy upstream names must resolve (`getent hosts`); apps read configs that must be valid (`python3 -m json.tool file.json`); units must reference real paths (`systemctl cat`, `systemd-analyze verify`).

### Disk and log emergencies
A full log volume can take down a host. Free space safely first (without restarting a service you cannot restart), then fix the cause so it does not recur.
- A deleted file held open by a process keeps its space (see `lsof +L1`); truncating releases it.
- logrotate rotates by config in `/etc/logrotate.d/`; test with `logrotate -d <file>` (dry run) and `logrotate -f <file>`. Read its error output: syntax, permissions, `su` directives and `postrotate` actions matter.
- Typical options: `rotate N`, `daily`, `compress`, `missingok`, `notifempty`, `create`, `copytruncate`, `postrotate ... endscript`. A running process needs to reopen its log file after rotation (signal/reload) or you use `copytruncate`, with its trade-offs.

### Change safely under pressure
- Back up a config before editing (`cp -a file file.bak`).
- Make one change at a time and verify it.
- Prefer reversible, minimal actions; avoid broad restarts of unrelated services.
- Validate configs before reloading (`nginx -t`).
- Record what you changed so the postmortem is accurate.

### Communication during an incident
Say what you know, what you do not, and what you are doing next. Keep one person coordinating while others investigate. Write down times and commands as you go; memory is unreliable at 3 AM.

```bash
script -a /tmp/incident.log     # record the terminal session
date -u; uptime                 # stamp the timeline
```
Escalate early if you are stuck, and hand over with a short summary of state, hypotheses ruled out, and next steps.

### After the incident
Blameless postmortem: impact, timeline, root causes, what went well, action items (monitoring, alerts on disk and inodes, config validation in CI, runbooks). Add detection so the same failure is caught earlier.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `systemctl --failed` | list failed units | `systemctl --failed` |
| `systemctl status` / `cat` | unit state and config | `systemctl cat myapp` |
| `journalctl -u` | unit logs | `journalctl -u myapp -b` |
| `ss -ltnp` | listeners | `ss -ltnp` |
| `curl -sv` | test the user path | `curl -sv http://localhost/` |
| `df -h` / `df -i` | disk and inodes | `df -hi` |
| `lsof +L1` | deleted but open files | `lsof +L1` |
| `logrotate -d/-f` | dry run / force rotation | `logrotate -d /etc/logrotate.d/app` |
| `nginx -t` | validate proxy config | `nginx -t` |
| `python3 -m json.tool` | validate JSON | `python3 -m json.tool cfg.json` |
| `getent hosts` | name resolution check | `getent hosts app.backend` |

## Common failure patterns

- 502 from the proxy → upstream down, wrong host/port, or name not resolving → proxy error log, `getent hosts`, backend unit.
- Backend crashes at start → invalid or missing config, bad path, wrong user → `journalctl -u`, validate the config file.
- Works now, breaks after reboot → unit not enabled or fix only applied to the running process → `systemctl is-enabled`.
- Disk alert, freeing space does nothing → open deleted file or rotation misconfigured → `lsof +L1`, `logrotate -d`.
- logrotate errors out → syntax, permissions or a `postrotate` script failing → read its output, run in debug mode.
- Fixed one problem, another appears → multiple faults → retest from the user's view after every step.
- Service restart is forbidden → use signals/reload or truncate rather than stop/start.

## Troubleshooting method

1. Confirm the impact from the user's view (`curl`), and note the time.
2. Check `systemctl --failed`, resources (`df -h`, `df -i`, `uptime`, `free`).
3. Walk the request path outside in; read logs at each hop.
4. Form one hypothesis at a time and test it; change one thing per step.
5. After each fix, retest from the outermost point.
6. Confirm persistence across reboot (`is-enabled`, config saved) and that constraints (no restart, keep data) held.
7. Write down timeline and follow-ups.

## Practice

- `in02` 3 AM: /var/log/myapp is 97% full — free space under a no-restart constraint and repair rotation
- `in01` Friday 17:55: the shop is down — chase a multi-fault outage through a proxy and app

## Going further

- [Google SRE Book: Managing Incidents](https://sre.google/sre-book/managing-incidents/)
- [Google SRE Book: Effective Troubleshooting](https://sre.google/sre-book/effective-troubleshooting/)
- [Google SRE Book: Postmortem Culture](https://sre.google/sre-book/postmortem-culture/)
- [Google SRE Workbook: Incident Response](https://sre.google/workbook/incident-response/)
- [logrotate(8)](https://man7.org/linux/man-pages/man8/logrotate.8.html)
- [journalctl(1)](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html)
