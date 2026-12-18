ID=cp04; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: the on-call shift from hell"
DESC="You just took the pager. The orders API is down, and the previous on-call left this note:

  'api keeps restarting, disk alert on /var/lib/api, some customers get certificate
   warnings, and the export job from last night never finished. Also oncall2 starts
   tomorrow and needs to be able to restart the api. Good luck.'

Architecture: nginx (https://localhost, port 443) -> /api/ -> http://api.internal:7100
(api.service, Python, config in /etc/api/api.env, data on its own volume /var/lib/api).

Restore service, then leave the system better than you found it:
1. api.service is active and healthy (http://127.0.0.1:7100/api/health returns ok)
2. /var/lib/api has at least 30 MB free and is not filling up again, with orders.db intact
   (no rows lost). Debug logging must be off.
3. api.internal resolves to this machine
4. https://localhost serves a certificate that is currently valid for at least 30 more
   days, with SAN DNS:localhost
5. New orders work end to end: POST https://localhost/api/orders returns 201
6. A new user 'oncall2' can run 'sudo systemctl restart api' without a password, and
   nothing else as root
7. Write a short postmortem in /home/admin/postmortem.md with the sections
   '## Timeline', '## Root causes' (one bullet per cause you found) and '## Action items'

Check: sadcheck"
HINTS=("Triage from the outside in: curl -vk https://localhost/api/health, then systemctl --failed, journalctl -u api -e, df -h, getent hosts api.internal."
       "Write failures with free disk space usually mean a lock: lsof /var/lib/api/orders.db. A crash loop needs 'systemctl reset-failed' after the fix if it hit the start limit."
       "Renewing a self-signed cert: openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost ... then 'nginx -t && systemctl reload nginx'.")
SOLUTION="Six faults, five root causes:
1. /etc/api/api.env has 'API_TOKN=' (typo): the app exits 'API_TOKEN is not set'. Fix the name.
2. API_DEBUG=1 makes the app write debug.log until the volume is full. Set API_DEBUG=0, delete debug.log
   (orders.db must stay), restart api.
3. /etc/hosts maps api.internal to an old IP: set 127.0.0.1, reload nginx (it resolves upstreams at start).
4. The nginx certificate expired: issue a new one, nginx -t, reload.
5. Even with free space, inserts fail 'database is locked': the stuck 'nightly-export' process holds an
   exclusive transaction on orders.db. Kill it.
6. useradd -m oncall2; echo 'oncall2 ALL=(root) NOPASSWD: /usr/bin/systemctl restart api' > /etc/sudoers.d/oncall2
7. A good postmortem is blameless: timeline, causes, and action items (alerting on disk, cert expiry monitoring,
   config validation in CI, timeouts on export jobs)."
bdcert() { # key subj san start end out
  local d; d=$(mktemp -d); : > "$d/idx"; echo 01 > "$d/ser"; mkdir "$d/new"
  printf '[ca]\ndefault_ca=CA\n[CA]\ndatabase=%s/idx\nserial=%s/ser\nnew_certs_dir=%s/new\ndefault_md=sha256\npolicy=pol\nunique_subject=no\n[pol]\ncommonName=supplied\n[ext]\nsubjectAltName=%s\nbasicConstraints=CA:FALSE\n' "$d" "$d" "$d" "$3" > "$d/c.cnf"
  openssl req -new -key "$1" -subj "$2" -out "$d/r.csr"
  openssl ca -batch -config "$d/c.cnf" -selfsign -keyfile "$1" -in "$d/r.csr" -out "$6" -notext -startdate "$4" -enddate "$5" -extensions ext >/dev/null 2>&1
  rm -rf "$d"
}
setup() {
  mkdisk /var/lib/api 64
  mkdir -p /etc/api /opt/api
  cat > /opt/api/api.py <<'PY'
import json, os, sqlite3, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
if not os.environ.get("API_TOKEN"):
    sys.exit("FATAL: API_TOKEN is not set")
DATA = os.environ.get("API_DATA_DIR", "/var/lib/api")
DB = os.path.join(DATA, "orders.db")
if os.environ.get("API_DEBUG") == "1":
    def chatter():
        while True:
            try:
                with open(os.path.join(DATA, "debug.log"), "a") as f:
                    f.write(("DEBUG " + time.strftime("%H:%M:%S") + " cache dump " + "x" * 200 + "\n") * 100)
            except OSError:
                pass
            time.sleep(0.5)
    threading.Thread(target=chatter, daemon=True).start()
class H(BaseHTTPRequestHandler):
    def reply(self, code, body):
        b = (body + "\n").encode(); self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if self.path == "/api/health": return self.reply(200, "ok")
        if self.path == "/api/orders":
            c = sqlite3.connect(DB, timeout=2); n = c.execute("select count(*) from orders").fetchone()[0]; c.close()
            return self.reply(200, json.dumps({"orders": n}))
        self.reply(404, "not found")
    def do_POST(self):
        if self.path != "/api/orders": return self.reply(404, "not found")
        n = int(self.headers.get("Content-Length", 0)); body = self.rfile.read(n).decode()
        try:
            c = sqlite3.connect(DB, timeout=2); c.execute("insert into orders(item) values(?)", (body,)); c.commit(); c.close()
            self.reply(201, "created")
        except sqlite3.Error as e:
            sys.stderr.write(f"api: insert failed: {e}\n"); self.reply(500, "error: " + str(e))
print("api listening on 127.0.0.1:7100", flush=True)
ThreadingHTTPServer(("127.0.0.1", 7100), H).serve_forever()
PY
  printf 'API_TOKN=7f3c9a1e\nAPI_DATA_DIR=/var/lib/api\nAPI_DEBUG=1\n' > /etc/api/api.env
  printf '[Unit]\nDescription=Orders API\nAfter=network.target\n[Service]\nEnvironmentFile=/etc/api/api.env\nExecStart=/usr/bin/python3 /opt/api/api.py\nRestart=always\nRestartSec=5\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/api.service
  python3 -c "
import sqlite3; c=sqlite3.connect('/var/lib/api/orders.db'); c.execute('create table orders(id integer primary key, item text)')
c.executemany('insert into orders(item) values(?)', [('item-%d'%i,) for i in range(1,251)]); c.commit()"
  cat > /usr/local/bin/nightly-export <<'PY'
#!/usr/bin/python3
import sqlite3, time
c = sqlite3.connect("/var/lib/api/orders.db", isolation_level=None)
c.execute("BEGIN EXCLUSIVE"); c.execute("update orders set item=item where id=1")
time.sleep(10**9)
PY
  chmod 755 /usr/local/bin/nightly-export
  setsid /usr/local/bin/nightly-export >/dev/null 2>&1 </dev/null &
  sleep 1
  dd if=/dev/zero of=/var/lib/api/debug.log bs=1M status=none 2>/dev/null || true
  echo "10.20.0.15 api.internal" >> /etc/hosts
  mkdir -p /etc/nginx/tls; openssl genrsa -out /etc/nginx/tls/api.key 2048 2>/dev/null; chmod 600 /etc/nginx/tls/api.key
  bdcert /etc/nginx/tls/api.key /CN=localhost DNS:localhost 240101000000Z 250101000000Z /etc/nginx/tls/api.crt
  cat > /etc/nginx/sites-available/default <<'N'
server {
  listen 443 ssl default_server;
  ssl_certificate /etc/nginx/tls/api.crt;
  ssl_certificate_key /etc/nginx/tls/api.key;
  location /api/ { proxy_pass http://api.internal:7100; proxy_connect_timeout 2s; }
}
N
  systemctl daemon-reload; systemctl enable --now api nginx 2>/dev/null; true
}
check() {
  milestone "1. API service"
  need "api.service active" systemctl is-active api
  need "api health ok on 127.0.0.1:7100" bash -c '[ "$(curl -s --max-time 3 http://127.0.0.1:7100/api/health)" = ok ]'
  milestone "2. Disk"
  need "at least 30 MB free on /var/lib/api" bash -c '[ $(df -BM --output=avail /var/lib/api | tail -1 | tr -dc 0-9) -ge 30 ]'
  need "debug logging off" bash -c '! grep -qx "API_DEBUG=1" /etc/api/api.env'
  local a b; a=$(df -B1 --output=used /var/lib/api | tail -1); sleep 1.5; b=$(df -B1 --output=used /var/lib/api | tail -1)
  need "volume not filling up" test "$b" -le "$((a + 65536))"
  need "orders.db intact (no rows lost)" bash -c '[ "$(sqlite3 -cmd ".timeout 2000" /var/lib/api/orders.db "pragma integrity_check")" = ok ] && [ $(sqlite3 -cmd ".timeout 2000" /var/lib/api/orders.db "select count(*) from orders where item like \"item-%\"") -ge 250 ]'
  milestone "3. Name resolution"
  need "api.internal resolves to 127.0.0.1" bash -c '[ "$(getent hosts api.internal | awk "{print \$1}" | head -1)" = 127.0.0.1 ]'
  milestone "4. Certificate"
  need "served cert valid for 30+ days" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 -noout -checkend 2592000'
  need "served cert has SAN DNS:localhost" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 -noout -ext subjectAltName | grep -q DNS:localhost'
  need "served cert is already valid (not future-dated)" bash -c 'nb=$(echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 -noout -startdate | cut -d= -f2); [ $(date -d "$nb" +%s) -le $(date +%s) ]'
  milestone "5. End to end"
  need "POST https://localhost/api/orders returns 201" bash -c '[ "$(curl -sk --max-time 5 -o /dev/null -w %{http_code} -X POST --data sadcheck https://localhost/api/orders)" = 201 ]'
  milestone "6. Access for oncall2"
  need "oncall2 can 'sudo -n systemctl restart api'" sudo -u oncall2 sudo -n systemctl restart api
  sleep 1
  need "oncall2 cannot read /etc/shadow via sudo" bash -c '! sudo -u oncall2 sudo -n cat /etc/shadow'
  need "oncall2 cannot stop other services" bash -c '! sudo -u oncall2 sudo -n systemctl stop nginx'
  milestone "7. Postmortem"
  local pm=/home/admin/postmortem.md
  need "postmortem has Timeline, Root causes, Action items" bash -c "grep -q '^## Timeline' $pm && grep -q '^## Root causes' $pm && grep -q '^## Action items' $pm"
  need "at least 4 root causes listed" bash -c "[ \$(awk '/^## Root causes/{f=1;next} /^## /{f=0} f && /^[[:space:]]*[-*] /' $pm | wc -l) -ge 4 ]"
}
solve() {
  sed -i 's/^API_TOKN=/API_TOKEN=/; s/^API_DEBUG=1/API_DEBUG=0/' /etc/api/api.env
  systemctl stop api; rm -f /var/lib/api/debug.log
  pkill -f nightly-export
  grep -v api.internal /etc/hosts > /tmp/h; echo "127.0.0.1 api.internal" >> /tmp/h; cat /tmp/h > /etc/hosts
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost \
    -keyout /etc/nginx/tls/api.key -out /etc/nginx/tls/api.crt 2>/dev/null
  systemctl reset-failed api; systemctl start api; nginx -t && systemctl reload nginx
  useradd -m -s /bin/bash oncall2
  echo 'oncall2 ALL=(root) NOPASSWD: /usr/bin/systemctl restart api' > /etc/sudoers.d/oncall2; chmod 440 /etc/sudoers.d/oncall2
  cat > /home/admin/postmortem.md <<'MD'
# Postmortem: orders API outage

## Timeline
- 02:10 nightly export started and never finished
- 03:00 disk alert on /var/lib/api; api crash-looping after a config change

## Root causes
- typo API_TOKN in /etc/api/api.env made the api exit at start
- API_DEBUG=1 filled /var/lib/api with debug.log
- stale /etc/hosts entry for api.internal
- nginx certificate expired
- stuck nightly-export held an exclusive lock on orders.db

## Action items
- alert on disk usage and certificate expiry
- validate config files in CI; add a timeout to the export job
MD
  sleep 1.5
}
