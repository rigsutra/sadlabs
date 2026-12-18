ID=sh05; TOPIC=scripting; LEVEL=medium; TYPE=do; TIME=20
TITLE="Write svc-report: JSON to CSV"
DESC="The monitoring export /home/admin/services.json is a JSON array of objects
with fields name, status and uptime_hours (some fields may be missing).

Task: create an executable /usr/local/bin/svc-report:
  svc-report FILE.json
Print CSV to stdout: first the header line 'name,status,uptime_hours', then one
line per service whose status is NOT exactly \"healthy\" (a missing status counts
as not healthy), sorted by name (plain byte order). A missing field is an empty
value. Values never contain commas, so no quoting is needed; print numbers as
given. An empty list prints only the header.
No argument or unreadable file: usage on stderr, exit 2.

Check: sadcheck"
HINTS=("jq can emit a header as a literal array: jq -r '[\"name\",\"status\",\"uptime_hours\"], (...) | join(\",\")'"
       "Use select(.status != \"healthy\"), sort_by(.name), and (.field // \"\") to turn null into an empty value.")
SOLUTION="#!/bin/bash
[ \$# -eq 1 ] && [ -r \"\$1\" ] || { echo 'usage: svc-report FILE.json' >&2; exit 2; }
jq -r '[\"name\",\"status\",\"uptime_hours\"], (map(select(.status != \"healthy\")) | sort_by(.name)[] | [.name,.status,.uptime_hours] | map(. // \"\" | tostring)) | join(\",\")' \"\$1\""
setup() {
  cat > /home/admin/services.json <<'J'
[{"name":"api","status":"healthy","uptime_hours":720},
 {"name":"worker","status":"degraded","uptime_hours":12.5},
 {"name":"cache","status":"down","uptime_hours":0},
 {"name":"billing","uptime_hours":3},
 {"name":"auth","status":"healthy"}]
J
  chown admin: /home/admin/services.json
}
check() {
  local S=/usr/local/bin/svc-report d got want rc
  [ -x $S ] || { bad "$S is missing or not executable"; return; }
  d=$(mktemp -d)
  cat > "$d/in file.json" <<'J'
[{"name":"zeta","status":"down","uptime_hours":0},
 {"name":"api","status":"healthy","uptime_hours":720},
 {"name":"worker","status":"degraded","uptime_hours":12.5},
 {"name":"billing","uptime_hours":3},
 {"name":"auth","status":"healthy"},
 {"name":"mail","status":"down"},
 {"status":"unknown","uptime_hours":7},
 {"name":"cache","status":"Healthy","uptime_hours":1}]
J
  want=$'name,status,uptime_hours\n,unknown,7\nbilling,,3\ncache,Healthy,1\nmail,down,\nworker,degraded,12.5\nzeta,down,0'
  got=$(LC_ALL=en_US.UTF-8 timeout 10 $S "$d/in file.json" 2>/dev/null); rc=$?
  if [ $rc -eq 0 ] && [ "$got" = "$want" ]; then ok "filtering, sorting, missing fields and header correct"; else bad "wrong CSV for the test input (exit $rc, got: $(echo "$got" | tr '\n' '|'))"; fi
  echo '[]' > "$d/e.json"
  got=$(timeout 10 $S "$d/e.json" 2>/dev/null)
  [ "$got" = "name,status,uptime_hours" ] && ok "empty list: header only" || bad "empty list should print only the header"
  echo '[{"name":"a","status":"healthy","uptime_hours":1}]' > "$d/h.json"
  got=$(timeout 10 $S "$d/h.json" 2>/dev/null)
  [ "$got" = "name,status,uptime_hours" ] && ok "all healthy: header only" || bad "all-healthy input should print only the header"
  timeout 10 $S >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "no argument: usage on stderr, exit 2" || bad "no argument should print usage and exit 2"
  timeout 10 $S "$d/nope.json" >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "missing file: usage on stderr, exit 2" || bad "missing file should print usage and exit 2"
  rm -rf "$d"
}
solve() {
  cat > /usr/local/bin/svc-report <<'SH'
#!/bin/bash
[ $# -eq 1 ] && [ -r "$1" ] || { echo 'usage: svc-report FILE.json' >&2; exit 2; }
jq -r '["name","status","uptime_hours"], (map(select(.status != "healthy")) | sort_by(.name)[] | [.name,.status,.uptime_hours] | map(. // "" | tostring)) | join(",")' "$1"
SH
  chmod 755 /usr/local/bin/svc-report
}
