# Linux Foundations

> Every server you will ever run, debug or secure is operated from a terminal; these basics are the alphabet that everything else is written in.

## Concepts

**The filesystem is one tree.** Everything hangs off `/` (root). Your home is `/home/<user>` (shortcut `~`). `.` is the current directory, `..` is its parent. Paths starting with `/` are absolute; others are relative to where you are (`pwd`).

**Hidden files** start with a dot (`.profile`, `.ssh`). `ls` skips them unless you add `-a`.

**Everything is a file, and files are text more often than not.** Configs, logs and scripts can be read with `cat`, searched with `grep`, and edited with `nano`/`vim`.

**Streams and pipes.** Each program has standard input (0), standard output (1) and standard error (2). `>` redirects stdout to a file, `>>` appends, `2>` redirects stderr, and `|` connects one program's stdout to the next program's stdin. Small tools chained together do big jobs.

**Permissions.** `ls -l` shows `-rwxr-x---`: file type, then read/write/execute for owner, group and others. Numerically r=4, w=2, x=1, so 750 means owner rwx, group r-x, others nothing. Only root can change a file's owner. Directories need `x` to be entered.

**Processes.** Every running program has a PID. `kill` does not necessarily kill: it sends a signal. SIGTERM (15, the default) asks the program to stop and lets it clean up. SIGKILL (9) cannot be caught and gives no chance to clean up, so it is the last resort.

**Environment and PATH.** Environment variables are inherited by child processes. `PATH` is a colon-separated list of directories searched when you type a command name. `export` only affects the current shell; to make something permanent, put it in a startup file such as `~/.profile` (login shells) or `~/.bashrc` (interactive shells).

**Archives.** `tar` bundles many files into one; `gzip` compresses. `.tar.gz` is both. Always list (`-t`) before extracting.

**Services.** On modern Linux, systemd starts and supervises background services. "Running now" (`start`/`stop`) and "starts at boot" (`enable`/`disable`) are two separate switches.

**Superuser.** `sudo` runs one command as root. Use it deliberately and only when needed.

## Command toolkit

| command | what it does |
|---|---|
| `pwd` | print the current directory |
| `ls -la` | list all files with details |
| `cd DIR` | change directory (`cd ..` up, `cd` home) |
| `cat FILE` | print a file |
| `less FILE` | page through a file (`q` quits) |
| `find DIR -name P -size +1M` | find files by name, size, type |
| `grep -rn WORD DIR` | search text recursively with line numbers |
| `grep -v PATTERN` | hide matching lines |
| `cut -d, -f2` | pick a column from delimited text |
| `sort`, `sort -u`, `uniq -c` | order lines, de-duplicate, count |
| `wc -l` | count lines |
| `> file`, `>> file`, `2> file` | redirect stdout, append, redirect stderr |
| `chmod 600 FILE` | change permissions |
| `chown USER FILE` | change owner (needs root) |
| `ps aux`, `pgrep NAME` | list processes, find PIDs |
| `kill PID`, `kill -9 PID` | send SIGTERM, send SIGKILL |
| `export VAR=value` | set an environment variable |
| `command -v NAME` | show where a command lives |
| `tar -czf / -xzf / -tzf` | create, extract, list `.tar.gz` |
| `sed -i 's/a/b/' FILE` | edit a file in place |
| `systemctl start/enable/status NAME` | control services |
| `man CMD`, `CMD --help` | built-in documentation |

## Common mistakes

- Forgetting `-a` and concluding a file "does not exist".
- Using `uniq` without `sort` first (it only collapses adjacent duplicates).
- Leaving a glob like `*.log` unquoted so the shell expands it before `find` sees it.
- Using `>` when you meant `>>` and wiping out a file.
- Mixing up `2>` and `>`: stderr and stdout go to different places.
- Reaching for `chmod 777` or `kill -9` instead of understanding the problem.
- Replacing text globally when the same key appears in several config sections.
- Using `export` in a terminal and expecting it to survive a new login.
- Running `enable` and expecting the service to start now (or the reverse with `start`).
- Editing a config without a backup, or without checking your change afterward.

## Practice

1. fd01 Find your way around: follow a trail of notes to a code word.
2. fd02 Find files: count large log files under a directory tree.
3. fd03 Search inside files: pick the active setting out of several configs.
4. fd04 Pipes and redirection: build a clean user list and capture only error output.
5. fd05 Permissions 101: lock down two files and hand one to another user.
6. fd06 Processes 101: find a process and stop it politely.
7. fd07 Environment and PATH: make a command and a variable permanent.
8. fd08 Archives: unpack a release and back up logs selectively.
9. fd09 Edit a config file: change one value in the right section only.
10. fd10 Services basics: start a service, enable it, and identify its main process.

Start one with `./sad start fd01`, and check your work with `sadcheck` inside the lab.

## Going further

- The Linux command line, free book: https://linuxcommand.org/tlcl.php
- GNU coreutils manual: https://www.gnu.org/software/coreutils/manual/
- GNU grep manual: https://www.gnu.org/software/grep/manual/
- Bash reference manual: https://www.gnu.org/software/bash/manual/
- `man 7 signal`, `man 1 chmod`, `man 1 tar`, `man 5 systemd.service`: https://man7.org/linux/man-pages/
- systemd documentation: https://www.freedesktop.org/software/systemd/man/
