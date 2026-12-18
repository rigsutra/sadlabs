# Linux Security Basics & Incident Response

> Why it matters: servers get compromised; you must spot privilege-escalation paths and persistence quickly, remove them completely, and keep baseline permissions tight.

## Concepts

### Least privilege and the attack surface
Give every user, process and file only the access required. Review what is listening (`ss -ltnp`), who can log in (`/etc/passwd`, `authorized_keys`), what runs as root, and what is writable by others.

### SUID/SGID binaries
A setuid-root file runs with root's rights regardless of who starts it. A few are legitimate (`passwd`, `sudo`, `mount`, `su`); an unexpected one, especially one that can spawn a shell or run commands, is a privilege-escalation backdoor.

```bash
find / -xdev -perm -4000 -type f 2>/dev/null          # SUID
find / -xdev -perm -2000 -type f 2>/dev/null          # SGID
chmod u-s /path/to/binary
```
Compare the list against what the package manager expects: `dpkg -S /path` says which package owns a file, `debsums -c` reports modified package files. A binary owned by no package in an odd location (`/usr/local`, `/tmp`, `/var/tmp`, a hidden directory) is suspicious.

### Persistence: where malware hides to survive
Attackers re-launch themselves from many places. A thorough sweep covers:
- cron: `crontab -l -u <user>`, `/etc/crontab`, `/etc/cron.*`, `/var/spool/cron/crontabs/`
- systemd: `systemctl list-unit-files --state=enabled`, `/etc/systemd/system/`, timers (`systemctl list-timers`)
- login shells: `~/.bashrc`, `~/.profile`, `/etc/profile`, `/etc/profile.d/*`, `/etc/bash.bashrc`
- SSH: unexpected keys in `~/.ssh/authorized_keys`
- boot: `/etc/rc.local`, init scripts, `/etc/ld.so.preload`
- other: new users, `/etc/sudoers.d`, `at` jobs

Order matters: kill the persistence first (or the process respawns), then the process, then delete the files. Capture evidence (paths, hashes, `ps` output) before deleting.

```bash
ps -eo pid,ppid,user,lstart,cmd --forest
ls -l /proc/<pid>/exe ; cat /proc/<pid>/cmdline | tr '\0' ' '
grep -r '<suspicious-name>' /etc /root /home /var/spool 2>/dev/null
```
Look for recently modified files: `find / -xdev -mmin -120 -type f 2>/dev/null | head`.

### File permission hygiene
- `/etc/shadow` should be `640 root:shadow` (or `600`); never world-readable.
- SSH host private keys `600 root:root`; public keys may be `644`.
- No world-writable files in `/etc`; world-writable directories must have the sticky bit (`/tmp` is `1777`).
- Never "fix" with a blanket `chmod -R`; changing modes broadly can break logins, sudo or packages.

```bash
find /etc -xdev -type f -perm -0002 -ls            # world-writable files
find / -xdev -type d -perm -0002 ! -perm -1000 -ls # writable dirs without sticky bit
stat -c '%a %U:%G %n' /etc/shadow /etc/ssh/ssh_host_*_key
```
Check the package defaults with `dpkg --verify` and compare.

### Logs and auditing
`journalctl -u ssh`, `/var/log/auth.log`, `last`, `lastb`, `w` show logins. Unknown outbound connections appear in `ss -tnp`. Do the investigation from the evidence, not assumptions.

### Response flow
Contain, eradicate, recover, learn. Remove access paths and persistence, rotate credentials the attacker could have seen, restore from known-good sources, then write down what happened.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `find -perm` | find by mode/SUID | `find / -xdev -perm -4000 -type f` |
| `stat -c` | show mode and owner | `stat -c '%a %U:%G %n' /etc/shadow` |
| `dpkg -S` / `debsums` | map files to packages, verify | `dpkg -S /usr/bin/passwd` |
| `ps --forest` | process tree | `ps -eo pid,ppid,cmd --forest` |
| `ss -tnp` | connections with PIDs | `ss -tnp` |
| `crontab -l -u` | user cron | `crontab -l -u www-data` |
| `systemctl list-unit-files` | enabled units | `systemctl list-unit-files --state=enabled` |
| `last` / `lastb` | login history | `last -n 20` |
| `grep -r` | hunt for indicators | `grep -rI 'xmrig' /etc` |
| `chattr` / `lsattr` | attributes (attackers use them too) | `lsattr -R /tmp 2>/dev/null` |

## Common failure patterns

- Unknown process burns CPU and returns after kill → persistence via cron, systemd, shell profile or a watchdog → sweep every location above.
- Process name mimics a system one (`kdev...`) → masquerading → `/proc/<pid>/exe`, `dpkg -S`.
- Ordinary user gets root easily → SUID binary, over-broad sudoers, writable root-owned script → `find -perm -4000`, `sudo -l`.
- Compliance scan flags permissions → drift from defaults → compare with `dpkg --verify`, fix targeted files only.
- Logins break after a permissions "fix" → shadow/ssh files given wrong owner or mode → check owner and group as well as mode.
- Deleted malware reappears → a parent, timer, or login hook still exists → find what executes it.
- Unknown listening port → unauthorised service → `ss -ltnp`, trace its unit.

## Troubleshooting method

1. Establish the facts: what is running, as whom, since when (`ps`, `ss`, `last`).
2. Preserve evidence: record paths, hashes (`sha256sum`) and command lines.
3. Find persistence everywhere (cron, systemd, profiles, SSH keys) before killing the process.
4. Remove the mechanisms, then the process, then the files; re-check after a minute and after a re-login.
5. Tighten permissions precisely, verifying owner, group and mode.
6. Verify nothing legitimate broke (login, sudo, services), and rotate any exposed secrets.

## Practice

- `sc03` Security audit: sensitive file permissions — correct baseline permissions without breaking logins
- `sc01` A backdoor SUID binary — hunt for privilege-escalation paths
- `sc02` The miner that always comes back — sweep every persistence mechanism

## Going further

- [OWASP Top 10](https://owasp.org/www-project-top-ten/)
- [OWASP Logging Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html)
- [Debian Security Manual](https://www.debian.org/doc/manuals/securing-debian-manual/)
- [credentials(7)](https://man7.org/linux/man-pages/man7/credentials.7.html) and [capabilities(7)](https://man7.org/linux/man-pages/man7/capabilities.7.html)
- [Debian Reference: authentication and access control](https://www.debian.org/doc/manuals/debian-reference/ch04.en.html)
- [NIST SP 800-61: Computer Security Incident Handling Guide](https://csrc.nist.gov/pubs/sp/800/61/r2/final)
