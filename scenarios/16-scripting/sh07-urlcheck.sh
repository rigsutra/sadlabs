ID=sh07; TOPIC=scripting; LEVEL=medium; TYPE=do; TIME=25
TITLE="Write urlcheck in Python: a tiny health checker"
DESC="Time to leave Bash. Write /usr/local/bin/urlcheck in python3, standard
library only (shebang #!/usr/bin/env python3, executable).
  urlcheck FILE
FILE has one URL per line; blank lines and lines starting with # are ignored.
For each URL, in file order, issue a GET with a 2 second timeout and print
'<URL> <STATUS>' where STATUS is the HTTP status code (4xx/5xx are statuses,
not errors), or the word ERROR if the connection fails or times out.
Exit 0 if every URL answered 2xx, otherwise exit 1. A missing argument or
unreadable FILE: usage on stderr, exit 2.

Check: sadcheck (starts local HTTP servers answering 200, 404 and 500, a
slow endpoint and a dead port)"
HINTS=("urllib.request.urlopen(url, timeout=2) raises urllib.error.HTTPError for 4xx/5xx (it has .code) and URLError / OSError for connection failures and timeouts.",
       "Catch HTTPError first (it is a subclass of URLError), then OSError. Use sys.exit(), and print results with flush so partial output survives.")
SOLUTION="#!/usr/bin/env python3
import sys, urllib.request, urllib.error
if len(sys.argv) != 2: print('usage: urlcheck FILE', file=sys.stderr); sys.exit(2)
try: lines = open(sys.argv[1]).read().splitlines()
except OSError: print('usage: urlcheck FILE', file=sys.stderr); sys.exit(2)
bad = False
for u in (l.strip() for l in lines):
    if not u or u.startswith('#'): continue
    try: s = urllib.request.urlopen(u, timeout=2).status
    except urllib.error.HTTPError as e: s = e.code
    except (OSError, ValueError): s = 'ERROR'
    if s == 'ERROR' or not 200 <= s < 300: bad = True
    print(u, s)
sys.exit(1 if bad else 0)"
setup() { mkdir -p /home/admin/work; chown admin: /home/admin/work; }
check() {
  local U=/usr/local/bin/urlcheck d pid rc got
  [ -x $U ] || { bad "$U is missing or not executable"; return; }
  d=$(mktemp -d)
  cat > "$d/srv.py" <<'PY'
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/slow": time.sleep(5)
        code = {"/err": 500, "/missing": 404}.get(self.path, 200)
        self.send_response(code); self.end_headers(); self.wfile.write(b"x")
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", 18777), H).serve_forever()
PY
  python3 "$d/srv.py" & pid=$!
  for _ in $(seq 1 30); do curl -s -o /dev/null http://127.0.0.1:18777/ok && break; sleep 0.2; done
  local B=http://127.0.0.1:18777
  printf '# my endpoints\n\n%s/ok\n  %s/ok  \n' $B $B > "$d/good.txt"
  got=$(timeout 10 $U "$d/good.txt" 2>/dev/null); rc=$?
  if [ $rc -eq 0 ] && [ "$got" = "$B/ok 200"$'\n'"$B/ok 200" ]; then ok "all 2xx: lines printed, comments/blank ignored, exit 0"; else bad "all-2xx case wrong (exit $rc, got: $(echo "$got" | tr '\n' '|'))"; fi
  printf '%s/ok\n%s/err\n%s/missing\nhttp://127.0.0.1:1/dead\n%s/slow\n%s/ok\n' $B $B $B $B $B > "$d/mixed.txt"
  local t0=$(date +%s)
  got=$(timeout 15 $U "$d/mixed.txt" 2>/dev/null); rc=$?
  local el=$(( $(date +%s) - t0 ))
  [ "$got" = "$B/ok 200"$'\n'"$B/err 500"$'\n'"$B/missing 404"$'\n'"http://127.0.0.1:1/dead ERROR"$'\n'"$B/slow ERROR"$'\n'"$B/ok 200" ] && ok "200/500/404/ERROR reported in file order" || bad "mixed case output wrong (got: $(echo "$got" | tr '\n' '|'))"
  [ $rc -eq 1 ] && ok "exit 1 when any URL is non-2xx or ERROR" || bad "mixed case should exit 1 (got $rc)"
  [ $el -le 6 ] && ok "slow URL abandoned after the 2s timeout (${el}s total)" || bad "timeout not honoured: took ${el}s"
  timeout 10 $U >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "no argument: usage on stderr, exit 2" || bad "no argument should print usage and exit 2"
  timeout 10 $U "$d/nope" >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "unreadable file: usage on stderr, exit 2" || bad "unreadable file should print usage and exit 2"
  head -1 $U | grep -q python3 && ok "script is python3" || bad "script should start with a python3 shebang"
  kill $pid 2>/dev/null; wait $pid 2>/dev/null; rm -rf "$d"
}
solve() {
  cat > /usr/local/bin/urlcheck <<'SH'
#!/usr/bin/env python3
import sys, urllib.request, urllib.error

def usage():
    print("usage: urlcheck FILE", file=sys.stderr)
    sys.exit(2)

if len(sys.argv) != 2:
    usage()
try:
    with open(sys.argv[1]) as f:
        lines = f.read().splitlines()
except OSError:
    usage()

failed = False
for line in lines:
    url = line.strip()
    if not url or url.startswith("#"):
        continue
    try:
        status = urllib.request.urlopen(url, timeout=2).status
    except urllib.error.HTTPError as e:
        status = e.code
    except (OSError, ValueError):
        status = "ERROR"
    if status == "ERROR" or not 200 <= status < 300:
        failed = True
    print(url, status, flush=True)
sys.exit(1 if failed else 0)
SH
  chmod 755 /usr/local/bin/urlcheck
}
