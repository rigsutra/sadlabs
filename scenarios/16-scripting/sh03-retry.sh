ID=sh03; TOPIC=scripting; LEVEL=medium; TYPE=do; TIME=25
TITLE="Write retry: run a command with backoff"
DESC="Deploys keep failing on flaky network calls. Write a generic wrapper.

Task: create an executable /usr/local/bin/retry:
  retry [-n ATTEMPTS] [-d DELAY] -- COMMAND [ARGS...]
  -n  maximum number of times COMMAND is run in total (default 3)
  -d  initial delay in seconds, may be fractional, e.g. 0.2 (default 1)
Run COMMAND; if it exits 0, stop and exit 0. If it fails, sleep DELAY, then
try again, doubling the delay each time (d, 2d, 4d, ...). No sleep after the
final attempt. When attempts run out, exit with COMMAND's LAST exit code.
Arguments must reach COMMAND intact (spaces preserved). Missing COMMAND or a
bad option: usage on stderr, exit 2.

Check: sadcheck (uses a flaky command and measures attempts and timing)"
HINTS=("getopts n:d: handles the options; after the loop 'shift \$((OPTIND-1))' leaves the command in \"\$@\". getopts already consumes the '--'."
       "Run with \"\$@\" (quoted), save rc=\$? immediately. Double a fractional number with awk: awk -v x=\"\$d\" 'BEGIN{print x*2}'.")
SOLUTION="#!/bin/bash
n=3 d=1
while getopts n:d: o; do case \$o in n) n=\$OPTARG;; d) d=\$OPTARG;; *) echo 'usage: retry [-n N] [-d SEC] -- CMD...' >&2; exit 2;; esac; done
shift \$((OPTIND-1))
[ \$# -gt 0 ] || { echo 'usage: retry [-n N] [-d SEC] -- CMD...' >&2; exit 2; }
a=1
while true; do
  \"\$@\"; rc=\$?
  [ \$rc -eq 0 ] && exit 0
  [ \$a -ge \$n ] && exit \$rc
  sleep \"\$d\"; d=\$(awk -v x=\"\$d\" 'BEGIN{print x*2}'); a=\$((a+1))
done"
setup() { mkdir -p /home/admin/work; chown admin: /home/admin/work; }
check() {
  local R=/usr/local/bin/retry d t0 t1 el rc n
  [ -x $R ] || { bad "$R is missing or not executable"; return; }
  d=$(mktemp -d)
  # flaky: succeeds on the K-th call, otherwise exits 7; counts calls in file $1
  flaky() { rm -f "$d/c"; local s=$(date +%s.%N); timeout 10 $R "$@" -- sh -c 'echo x >> "$0"; [ "$(wc -l < "$0")" -ge "$1" ] || exit 7' "$d/c" "$K" >/dev/null 2>&1; rc=$?
    el=$(awk -v a="$s" -v b="$(date +%s.%N)" 'BEGIN{print b-a}'); n=$(wc -l < "$d/c" 2>/dev/null || echo 0); }
  K=3; flaky -n 5 -d 0.2
  if [ $rc -eq 0 ] && [ "$n" -eq 3 ]; then ok "succeeds on 3rd try, exactly 3 attempts"; else bad "expected 3 attempts and exit 0 (got $n attempts, exit $rc)"; fi
  awk -v e="$el" 'BEGIN{exit !(e>=0.55 && e<1.5)}' && ok "backoff timing plausible (0.2 + 0.4 s, took ${el}s)" || bad "timing off: expected ~0.6s of sleeping, took ${el}s"
  K=99; flaky -n 3 -d 0.2
  if [ $rc -eq 7 ] && [ "$n" -eq 3 ]; then ok "gives up after 3 attempts with the command's exit code (7)"; else bad "expected 3 attempts and exit 7 (got $n attempts, exit $rc)"; fi
  awk -v e="$el" 'BEGIN{exit !(e>=0.55 && e<1.4)}' && ok "no sleep after the last attempt (took ${el}s)" || bad "timing off: expected ~0.6s total, took ${el}s"
  K=1; flaky -n 5 -d 0.5
  if [ $rc -eq 0 ] && [ "$n" -eq 1 ] && awk -v e="$el" 'BEGIN{exit !(e<0.4)}'; then ok "immediate success: one attempt, no sleep"; else bad "immediate success should run once with no sleep"; fi
  timeout 10 $R -n 1 -d 0.1 -- sh -c 'exit 42' >/dev/null 2>&1; [ $? -eq 42 ] && ok "last exit code (42) is propagated" || bad "exit code 42 was not propagated"
  [ "$(timeout 10 $R -n 2 -d 0.1 -- printf '%s|' 'a b' c 2>/dev/null)" = 'a b|c|' ] && ok "arguments with spaces are preserved" || bad "arguments were not passed intact"
  timeout 10 $R -n 2 >/dev/null 2>"$d/err"; [ $? -eq 2 ] && [ -s "$d/err" ] && ok "missing command: usage on stderr, exit 2" || bad "missing command should print usage and exit 2"
  rm -rf "$d"
}
solve() {
  cat > /usr/local/bin/retry <<'SH'
#!/bin/bash
n=3 d=1
usage() { echo 'usage: retry [-n N] [-d SEC] -- CMD...' >&2; exit 2; }
while getopts n:d: o; do case $o in n) n=$OPTARG;; d) d=$OPTARG;; *) usage;; esac; done
shift $((OPTIND-1))
[ $# -gt 0 ] || usage
a=1
while true; do
  "$@"; rc=$?
  [ $rc -eq 0 ] && exit 0
  [ $a -ge $n ] && exit $rc
  sleep "$d"; d=$(awk -v x="$d" 'BEGIN{print x*2}'); a=$((a+1))
done
SH
  chmod 755 /usr/local/bin/retry
}
