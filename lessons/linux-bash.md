# Linux Shell & Text Processing

> Why it matters: during an outage you usually have only a shell and a pile of logs; fast, correct pipelines turn raw text into answers.

## Concepts

### Everything is a stream of text
Programs read standard input (fd 0), write standard output (fd 1) and errors (fd 2). Pipes connect one program's output to the next one's input.

```bash
cat access.log | awk '{print $1}' | sort | uniq -c | sort -rn | head
cmd > out.txt 2> err.txt     # separate stdout and stderr
cmd > all.txt 2>&1           # merge them
cmd >> out.txt               # append
```

### Field and line tools
- `awk` splits each line into fields (`$1`, `$2`, ... `$NF`) and can do arithmetic, conditions and aggregation.
- `cut -d, -f3` picks delimited columns; `sort` orders lines; `uniq -c` counts only *adjacent* duplicates.
- `tr` translates or deletes characters; `grep -o` prints only the match; `sed` edits streams.

```bash
awk -F, '$3=="ops" {sum+=$4; n++} END {print sum/n}' data.csv
tr -cs 'A-Za-z' '\n' < book.txt | tr 'A-Z' 'a-z' | sort | uniq -c | sort -rn
```

### Number formatting
`printf "%.2f"` rounds. To truncate, use integer math (e.g. `int(x*100)/100` in awk).

### Structured data: JSON
Never parse JSON with regexes. `jq` filters it; JSON Lines files hold one object per line.

```bash
jq -r 'select(.status >= 500) | .user' events.jsonl | sort -u | wc -l
```

### Checksums
`sha256sum -c MANIFEST` verifies files against a manifest and prints `FAILED` for mismatches. `--quiet` hides OK lines.

### Quoting and word splitting
Unquoted variables are split on whitespace and glob-expanded. Always quote: `"$file"`, `"${arr[@]}"`.

```bash
for f in /srv/uploads/*; do cp -- "$f" /backup/; done   # safe
for f in $(ls /srv/uploads); do ...                       # breaks on spaces
```
Prefer `find ... -print0 | xargs -0`. Use `set -euo pipefail` in scripts, and `shellcheck` to catch bugs.

### Scripts and the shebang
The first line `#!/bin/bash` names the interpreter. The kernel reads it literally, byte for byte, so invisible characters there produce "bad interpreter" errors. Check with `file script.sh` and `head -1 script.sh | cat -A`. Scripts also need the execute bit (`chmod +x`), or run them as `bash script.sh`.

### /proc: the kernel's live view
`/proc/<pid>/` exposes each process (`cmdline`, `status`, `fd/`, `exe`). `/proc/net/tcp` and `/proc/net/tcp6` list sockets with addresses in hex (`0100007F:1F90` = 127.0.0.1:8080); state `0A` means LISTEN. Bash itself can do much without external tools: globbing `echo /dir/*`, `read` loops, `printf '%d' 0x1F90`.

```bash
while read -r line; do echo "$line"; done < /proc/net/tcp
printf '%d\n' 0x1F90
```

### Exploring without ls/find
The shell's glob and builtins work when binaries are missing: `echo *`, `echo **/*.key` (after `shopt -s globstar`), `compgen -G`, `[[ -f path ]]`.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `grep` | search text by pattern | `grep -E ' 5[0-9]{2} ' access.log` |
| `awk` | field processing, math | `awk '{s+=$NF} END{print s}' f` |
| `sort` / `uniq` | order / count unique lines | `sort f \| uniq -c \| sort -rn` |
| `cut` / `tr` | slice columns / translate chars | `cut -d: -f1 /etc/passwd` |
| `sed` | stream edit | `sed 's/\r$//' file` |
| `jq` | query JSON | `jq '.[] \| .name' f.json` |
| `sha256sum` | checksums | `sha256sum -c SUMS` |
| `xargs` | build commands from input | `find . -print0 \| xargs -0 rm` |
| `file` / `cat -A` | reveal file type / hidden chars | `cat -A run.sh \| head -2` |
| `ps` / `pgrep` | list processes | `ps -eo pid,comm,args` |
| `strings` / `lsof` | inspect binaries / open files | `ls -l /proc/1234/fd` |

## Common failure patterns

- `bad interpreter: No such file or directory` though the interpreter exists → invisible characters in the shebang line (line endings) → `cat -A` the first line, `file` the script.
- Script "works" but skips some files → unquoted variables or word splitting → read with `bash -x`, run `shellcheck`.
- `uniq -c` counts look wrong → input not sorted first → add `sort`.
- Counts off by one or case mismatches → header row or mixed case included → inspect with `head`, normalise with `tr`.
- Process name looks like a kernel thread (`[kworker]`) → disguised userland process → check `/proc/<pid>/exe`, `cmdline`, parent PID.
- A file keeps growing, unknown writer → find the process with the file open → `/proc/*/fd`, `lsof`, `fuser`.
- `Permission denied` running a script → missing execute bit or `noexec` mount → `ls -l`, `mount`.

## Troubleshooting method

1. Look at the data first (`head`, `wc -l`, `file`) before writing a pipeline.
2. Build the pipeline one stage at a time, checking the output after each `|`.
3. Quote everything; test with filenames that contain spaces.
4. Run scripts with `bash -x` and `set -euo pipefail` to see where they go wrong.
5. When tools are missing, fall back to shell builtins and `/proc`.
6. Sanity-check the result with an independent method (e.g. a second pipeline).

## Practice

- `lb01` Top talker: which IP is hammering the web server? — count and rank values in a log
- `lb03` Quick math: average score of one team — filter and aggregate CSV with awk
- `lb05` Release integrity: one file was tampered with — verify a checksum manifest
- `lb06` bad interpreter: No such file or directory — diagnose a script that will not execute
- `lb02` Something keeps writing to /var/log/noisy.log — trace a file back to its writer
- `lb04` Word histogram: the third most common word — normalise text and rank words
- `lb07` The backup script that skips files — debug a shell script's quoting
- `lb08` JSON logs: how many users hit a server error? — query structured logs with jq
- `lb09` No ls, no find, no sudo — explore the filesystem with shell builtins
- `lb10` Port audit without network tools — read socket state from /proc

## Going further

- [GNU Bash manual](https://www.gnu.org/software/bash/manual/bash.html)
- [GNU awk user's guide](https://www.gnu.org/software/gawk/manual/gawk.html)
- [jq manual](https://jqlang.github.io/jq/manual/)
- [proc(5) man page](https://man7.org/linux/man-pages/man5/proc.5.html)
- [ShellCheck](https://www.shellcheck.net/)
- [sha256sum(1) man page](https://man7.org/linux/man-pages/man1/sha256sum.1.html)
