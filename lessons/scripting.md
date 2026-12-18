# Shell Scripting for Ops

> A script is a runbook that cannot get tired: if it is safe, repeatable and honest about failure, it will save you at 3 a.m.; if not, it will make the outage bigger.

## Concepts


### Quoting
- Unquoted `$var` is split on whitespace and then expanded as a glob. A file called `my report.pdf` becomes two arguments.
- Rule: always write `"$var"`, `"$@"`, `"$(cmd)"`. Use single quotes when you want no expansion at all.
- Loop over files with a glob (`for f in "$dir"/*; do`), never over `$(ls)`.
- Use `--` before user-supplied names (`rm -- "$f"`) so a name like `-rf` is not read as an option.

### Exit codes
- Every command returns 0 for success, non-zero for failure. `$?` holds the last one.
- Your script's exit code is what cron, CI and other scripts see. Exit 0 only when the job really worked.
- Convention: 1 = general failure, 2 = misuse (bad arguments), 126/127 = cannot execute / not found, 128+N = killed by signal N.
- Print errors to stderr (`echo "msg" >&2`), data to stdout, so pipelines stay clean.

### set -euo pipefail
- `set -e` aborts on the first failing command, `-u` turns unset variables into errors, `-o pipefail` makes a pipeline fail if any stage fails.
- It is a safety net, not magic: commands in `if`, `&&`, `||` conditions are exempt. Handle expected failures explicitly (`cmd || true`, `if cmd; then`).
- `${var:-default}` gives a default; `${var:?message}` aborts with a message when unset.

### Traps and cleanup
- `trap 'rm -rf "$TMP"' EXIT` runs on normal exit, on `set -e` aborts and on most signals. Create temp space with `mktemp -d`, never a guessable name.
- Trap `INT TERM` if you need to do more than clean up; the EXIT trap alone covers the common case.

### Functions
- Define small functions (`log()`, `die()`, `usage()`), use `local` for variables, and return status with `return N`.
- Functions return an exit status, not a value. Print the value and capture it with `$(...)`, or set a global.

### Argument parsing with getopts
- `while getopts n:d:h opt; do case $opt in n) n=$OPTARG;; d) d=$OPTARG;; h) usage; exit 0;; *) usage >&2; exit 2;; esac; done; shift $((OPTIND-1))`
- A colon after the letter means the option takes a value. After the loop, `"$@"` holds the remaining positional arguments.
- Validate arguments early; print a `usage:` line and exit 2 on misuse.

### Here-docs and here-strings
- `cat > file <<'EOF' ... EOF` writes literal text (quoted delimiter = no expansion); unquoted `<<EOF` expands variables.
- `<<< "$var"` feeds a string to stdin. `while read -r line; do ...; done < file` reads line by line (always `-r`).

### Idempotency
- A good ops script can run twice with the same result. Test before you act: `id user || useradd user`, `mkdir -p`, `grep -qxF line file || echo line >> file`, `install -d`.

### When to switch to Python
- Switch when you need real data structures, JSON/YAML parsing beyond a jq one-liner, HTTP with timeouts and error handling, non-trivial string work, or tests.
- Stay in Bash for gluing commands together, pipelines, and short wrappers. Past roughly 100 lines of logic, ask whether Python is clearer.

### Debugging a script
- `bash -x script.sh` prints each command after expansion; set `PS4='+ ${LINENO}: '` for line numbers.
- Add `set -x` / `set +x` around the suspect block, and run `shellcheck` before you run the script.
- Test with awkward input: spaces, empty files, missing arguments, a leading dash, non-ASCII names.
- Reproduce failures in a throwaway directory so a bug cannot touch real data.

## Command toolkit


| Tool | Use it for |
|------|-----------|
| `shellcheck script.sh` | Static analysis; catches quoting and portability bugs |
| `bash -n script.sh` / `bash -x script.sh` | Syntax check / trace every command as it runs |
| `getopts`, `shift` | Option parsing and consuming arguments |
| `mktemp -d`, `trap` | Safe temp files with guaranteed cleanup |
| `awk`, `sort`, `uniq -c` | Counting, grouping and column work on text |
| `jq -r` | Querying and reshaping JSON |
| `[[ $s =~ regex ]]`, `${var#pat}`, `${var%pat}` | Parsing strings without spawning processes |
| `install -d`, `mkdir -p`, `mv -n`, `cp -n` | Idempotent and non-clobbering file operations |
| `timeout N cmd` | Stop a command that hangs |
| `python3 -c`, `urllib.request` | Stdlib-only HTTP, JSON and file logic |
| `curl -fsS --max-time N` | HTTP calls that fail loudly and never hang |

## Common failure patterns


- Unquoted variables: breaks on spaces, expands globs, and `rm -rf $DIR/` with an empty `DIR` becomes `rm -rf /`.
- Missing `set -e`: the script keeps going after a failed step and reports success.
- `cd dir; do stuff` when the `cd` failed: you just modified the wrong directory. Use `cd dir || exit 1`.
- Temp files in `/tmp/foo.$$` that are never removed after an error.
- Parsing `ls` output, or reading lines without `read -r` (backslashes are eaten) or `IFS=` (whitespace is trimmed).
- Checking `$?` too late: any command, even `echo`, resets it. Capture it straight away.
- A pipeline that hides failure: `fail | tee log` returns tee's status unless `pipefail` is on.
- Scripts that are not idempotent: second run duplicates lines or errors out on "already exists".
- Arithmetic on fractional numbers: Bash only does integers; use `awk` or `bc`.
- Forgetting a timeout on network calls, so a cron job hangs forever and the next run piles on top.

## Practice


1. sh01: write a small log summarizer with usage handling and exit codes
2. sh02: write an idempotent provisioning script
3. sh03: write a retry-with-backoff wrapper
4. sh04: harden a fragile deploy script
5. sh05: turn a JSON export into a filtered CSV report
6. sh06: organize files by date without clobbering anything
7. sh07: write a stdlib-only Python URL checker

## Going further


- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/bash.html)
- [ShellCheck](https://www.shellcheck.net/) and its [wiki of common mistakes](https://www.shellcheck.net/wiki/)
- [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html)
- [jq manual](https://jqlang.github.io/jq/manual/)
- [Python `urllib.request` docs](https://docs.python.org/3/library/urllib.request.html)
