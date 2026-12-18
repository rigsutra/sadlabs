ID=sh01; TOPIC=scripting; LEVEL=easy; TYPE=do; TIME=15
TITLE="Write logsum: summarize HTTP statuses"
DESC="Ops keeps pasting awk one-liners into chat. Turn it into a proper tool.

Task: create an executable /usr/local/bin/logsum with this behaviour.
  logsum FILE
FILE is an nginx-style access log; the HTTP status is the 9th whitespace-
separated field (see /home/admin/sample.log). Print one line per distinct
status as '<status> <count>' (single space), sorted by count descending;
ties are ordered by status ascending. An empty file prints nothing, exit 0.
File names may contain spaces.
With no argument, or a FILE that does not exist / is unreadable, print a line
starting with 'usage:' to stderr, print nothing to stdout, and exit 2.

Check: sadcheck (runs your script against several logs)"
HINTS=("awk can count with an associative array: c[\$9]++ ... END { for (s in c) print s, c[s] }"
       "Sort numerically on the count: sort -k2,2nr -k1,1. Quote \"\$1\" and test it with [ -r \"\$1\" ] before using it.")
SOLUTION="#!/bin/bash
[ \$# -eq 1 ] && [ -r \"\$1\" ] || { echo \"usage: logsum FILE\" >&2; exit 2; }
awk '{c[\$9]++} END{for(s in c) print s, c[s]}' \"\$1\" | sort -k2,2nr -k1,1"
setup() {
  for i in $(seq 1 40); do
    s=200; [ $((i%7)) -eq 0 ] && s=404; [ $((i%13)) -eq 0 ] && s=500
    echo "10.0.0.$((i%5)) - - [10/Oct/2024:13:55:$((i%60)) +0000] \"GET /p$i HTTP/1.1\" $s $((i*10))"
  done > /home/admin/sample.log
  chown admin: /home/admin/sample.log
}
check() {
  local S=/usr/local/bin/logsum d got
  [ -x $S ] || { bad "$S is missing or not executable"; return; }
  d=$(mktemp -d)
  gen() { local s=$1 n=$2 i; for ((i=0;i<n;i++)); do echo "1.2.3.4 - - [10/Oct/2024:00:00:00 +0000] \"GET /x HTTP/1.1\" $s 99"; done; }
  { gen 500 3; gen 200 5; gen 404 3; gen 301 1; } > "$d/my access.log"
  got=$(timeout 10 $S "$d/my access.log" 2>/dev/null); rc=$?
  if [ $rc -eq 0 ] && [ "$got" = $'200 5\n404 3\n500 3\n301 1' ]; then ok "counts, ordering and tie-break correct (file name with space)"
  else bad "wrong output for a normal log (got: $(echo "$got" | tr '\n' '|'), exit $rc)"; fi
  : > "$d/empty.log"
  got=$(timeout 10 $S "$d/empty.log" 2>/dev/null); rc=$?
  if [ $rc -eq 0 ] && [ -z "$got" ]; then ok "empty file: no output, exit 0"; else bad "empty file should print nothing and exit 0"; fi
  got=$(timeout 10 $S 2>"$d/err"); rc=$?
  if [ $rc -eq 2 ] && [ -z "$got" ] && grep -q '^usage:' "$d/err"; then ok "no argument: usage on stderr, exit 2"; else bad "no argument should print 'usage:' to stderr and exit 2 (exit $rc)"; fi
  got=$(timeout 10 $S "$d/nope.log" 2>"$d/err"); rc=$?
  if [ $rc -eq 2 ] && [ -z "$got" ] && grep -q '^usage:' "$d/err"; then ok "missing file: usage on stderr, exit 2"; else bad "missing file should print 'usage:' to stderr and exit 2 (exit $rc)"; fi
  rm -rf "$d"
}
solve() {
  cat > /usr/local/bin/logsum <<'SH'
#!/bin/bash
[ $# -eq 1 ] && [ -r "$1" ] || { echo "usage: logsum FILE" >&2; exit 2; }
awk '{c[$9]++} END{for(s in c) print s, c[s]}' "$1" | sort -k2,2nr -k1,1
SH
  chmod 755 /usr/local/bin/logsum
}
