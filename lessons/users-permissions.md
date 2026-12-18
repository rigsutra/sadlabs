# Users, Groups & Permissions

> Why it matters: most "it works for me but not for the service" bugs and many security incidents come down to who owns a file, who can read it and who may run what as root.

## Concepts

### Accounts live in a few files
- `/etc/passwd`: name, UID, GID, comment (GECOS), home, login shell.
- `/etc/shadow`: password hashes and aging data (root-only).
- `/etc/group`: groups and their supplementary members.

```bash
id alice                 # uid, primary group, supplementary groups
getent passwd alice
```
Each user has one primary group and any number of supplementary groups. UID 0 is root; system accounts usually have a `nologin` shell.

### Creating and changing users
```bash
groupadd atlas
useradd -m -c "Alice Smith" -G atlas -s /bin/bash alice   # -G = supplementary
usermod -aG docker alice        # -a is essential: without it groups are replaced
chage -d 0 alice                # force password change at next login
chpasswd <<< 'alice:Temp123'    # set password non-interactively
```
`useradd -m` creates the home directory; `-g` sets the primary group, `-G` the supplementary ones. Loop over a CSV with `while IFS=, read -r user name group shell; do ...; done`, skipping the header and watching for a missing trailing newline.

### Permission bits
`ls -l` shows `-rwxr-x---`: owner, group, others, each with read (4), write (2), execute (1).
- For directories, `x` means "may enter/traverse", `r` means "may list", `w` means "may create/delete entries".
- To reach a file you need `x` on *every* directory in its path. `namei -l /path/to/file` shows each component.

```bash
chmod 750 dir ; chmod u+x,g-w file ; chown alice:atlas file
namei -l /opt/app/bin/run
```

### umask and special bits
`umask 022` removes write for group and others from new files (files start at 666, directories at 777). Special bits:
- setgid on a directory (`chmod g+s`): new files inherit the directory's group.
- sticky bit (`+t`, as on `/tmp`): only the owner may delete their files.
- setuid on a file: runs as the file's owner.

```bash
chgrp atlas /srv/teams/atlas
chmod 2770 /srv/teams/atlas       # setgid + rwx for owner and group only
```
For group collaboration you need three things together: the right group, setgid on the directory, and group write on files (the creator's umask matters, or use default ACLs: `setfacl -d -m g::rwx dir`).

### ACLs
`getfacl` / `setfacl` give finer permissions per user or group. A `+` at the end of the mode in `ls -l` means ACLs exist, and they can override what the simple mode suggests.

### sudo and sudoers
`sudo` consults `/etc/sudoers` and `/etc/sudoers.d/*`. Always edit with `visudo` (or `visudo -cf file`) because a syntax error can lock everyone out. Rules are evaluated in order and the **last match wins**.

```sudoers
deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart nginx
```
Use absolute command paths and full arguments. Files in `/etc/sudoers.d` must be mode 0440, and their names must not contain `.` or end in `~`, or they are ignored. Least privilege means granting the exact command, never `ALL`.

### Locked and expired accounts
An account can fail login because of: a locked password (`!` in shadow, `passwd -l`), an expired account or password (`chage -l`), or a `nologin`/`false` shell. `passwd -S user` summarises the state; `usermod -U`, `chage`, and `chsh` change it. `su - user` needs a valid shell listed in `/etc/shells`.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `id` / `groups` | show identity and groups | `id alice` |
| `useradd` / `usermod` / `userdel` | manage users | `usermod -aG atlas bob` |
| `groupadd` / `gpasswd` | manage groups | `groupadd atlas` |
| `passwd` / `chage` | passwords and aging | `chage -l alice` |
| `chmod` / `chown` / `chgrp` | modes and ownership | `chmod 2770 dir` |
| `namei -l` | permissions along a path | `namei -l /a/b/c` |
| `getfacl` / `setfacl` | ACLs | `getfacl dir` |
| `visudo` | safe sudoers edit | `visudo -cf /etc/sudoers.d/deploy` |
| `sudo -l -U` | list a user's sudo rights | `sudo -l -U deploy` |
| `getent` | query user databases | `getent group atlas` |

## Common failure patterns

- `Permission denied` on a file that looks fine → a parent directory lacks `x`, an ACL, a `noexec` mount or an LSM → `namei -l`, `getfacl`, `mount`.
- Teammates cannot edit each other's files → wrong group, no setgid, restrictive umask → directory mode and group, `umask`.
- User "not in sudoers" or asked for a password → rule missing, ignored file, wrong order or syntax → `sudo -l -U`, `visudo -c`, file name/mode in `sudoers.d`.
- User lost supplementary groups → `usermod -G` without `-a` → compare `id` with expectations.
- Group change not visible in a session → groups load at login → start a new session or `newgrp`.
- `su` or login rejected despite right password → locked/expired account or bad shell → `passwd -S`, `chage -l`, `/etc/shells`.
- New user has no home → `-m` omitted → check `getent passwd`.

## Troubleshooting method

1. Identify exactly who (`id`) is trying to do what to which path.
2. Walk the path with `namei -l`; check owner, group, mode on every component.
3. Check extras: ACLs, attributes (`lsattr`), mount options, SELinux/AppArmor.
4. For sudo, use `sudo -l -U <user>` and validate syntax before leaving the session.
5. For logins, check account state (`passwd -S`, `chage -l`, shell).
6. Make the smallest change (no `chmod 777`), then test as the affected user (`sudo -u user ...`).

## Practice

- `up04` Permission denied on a script that is 755 — look past the file's own mode
- `up01` Onboarding day: create the new hires — script account creation from a CSV
- `up03` Least-privilege sudo for the deploy user — grant one command safely
- `up05` The service account can't log in — diagnose account state
- `up02` Team folder where everyone overwrites everyone — design shared-directory permissions

## Going further

- [useradd(8)](https://man7.org/linux/man-pages/man8/useradd.8.html)
- [chmod(1)](https://man7.org/linux/man-pages/man1/chmod.1.html) and [credentials(7)](https://man7.org/linux/man-pages/man7/credentials.7.html)
- [sudoers(5)](https://www.sudo.ws/docs/man/sudoers.man/)
- [acl(5)](https://man7.org/linux/man-pages/man5/acl.5.html)
- [Debian Reference: authentication and access control](https://www.debian.org/doc/manuals/debian-reference/ch04.en.html)
