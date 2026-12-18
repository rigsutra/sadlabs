ID=cp01; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: ship a service to production from scratch"
DESC="You are the DevOps engineer for 'notes', a small Python web service. Its source is in
the git repository /srv/git/notes.git. Nothing is deployed yet. Take it to production on
this server. Every requirement below is checked; sadcheck shows your progress.

1. Accounts & data
   - a system user 'notes' that cannot log in (shell /usr/sbin/nologin or /bin/false)
   - data directory /var/lib/notes owned by notes:notes, mode 750
2. Code
   - /opt/notes contains the code of release tag v1.2.0 (NOT main: main is work in progress)
3. Configuration
   - /etc/notes/notes.env containing NOTES_PORT=8085, NOTES_DB=/var/lib/notes/notes.db,
     NOTES_BIND=127.0.0.1 ; owned root:notes, mode 640 (the service must still read it)
4. Service
   - notes.service runs 'python3 /opt/notes/notes.py' as user notes with that env file,
     enabled at boot, active, listening ONLY on 127.0.0.1:8085
   - it must come back by itself within 5 seconds if the process is killed (kill -9)
5. Reverse proxy & TLS (nginx)
   - http://localhost/<anything> answers 301 to https://localhost/<anything>
   - https://localhost proxies to the app with a certificate whose SAN includes notes.local
   - https://localhost/version shows 1.2.0, and POST https://localhost/notes stores a note
     that GET https://localhost/notes returns
   - access log for this site goes to /var/log/nginx/notes.access.log
6. Backups
   - notes-backup.timer (enabled, active, runs daily) triggers notes-backup.service, which
     writes /var/backups/notes/notes-YYYY-MM-DD.tar.gz (today's date) containing notes.db

Read the app's code to learn its settings and endpoints. Check: sadcheck"
HINTS=("Work in order. Each numbered block is a milestone. Re-run sadcheck often to see which checks pass."
       "Code: git clone /srv/git/notes.git /opt/notes && git -C /opt/notes checkout v1.2.0. Service: [Service] User=, EnvironmentFile=, Restart=always."
       "TLS: openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=notes.local -addext 'subjectAltName=DNS:notes.local,DNS:localhost' ... In systemd unit files, a literal % must be written %%, e.g. \$(date +%%F).")
SOLUTION="A full production rollout touches almost every topic:
- useradd --system --shell /usr/sbin/nologin notes; install -d -o notes -g notes -m 750 /var/lib/notes
- git clone /srv/git/notes.git /opt/notes; git -C /opt/notes checkout v1.2.0   (main has a syntax error; v1.1.0 has a POST bug)
- /etc/notes/notes.env (root:notes 640): systemd reads EnvironmentFile as root before dropping privileges, so 640 is enough
- notes.service: User=notes, EnvironmentFile=/etc/notes/notes.env, ExecStart=/usr/bin/python3 /opt/notes/notes.py, Restart=always, RestartSec=1, WantedBy=multi-user.target
- nginx: a port-80 server with 'return 301 https://\$host\$request_uri;' and a 443 ssl server with proxy_pass http://127.0.0.1:8085 and access_log /var/log/nginx/notes.access.log
- notes-backup.service (Type=oneshot, ExecStart=/bin/sh -c 'mkdir -p /var/backups/notes && tar czf /var/backups/notes/notes-\$(date +%%F).tar.gz -C /var/lib/notes notes.db') + notes-backup.timer (OnCalendar=daily, Persistent=true)"
setup() {
  local src=/tmp/notes-src; rm -rf $src; mkdir -p $src; cd $src
  git init -q -b main; git config user.name "Dev Team"; git config user.email dev@example.com
  cat > notes.py <<'PY'
import json, os, sqlite3, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = "1.2.0"
DB = os.environ.get("NOTES_DB")
if not DB:
    sys.exit("FATAL: NOTES_DB is not set")
PORT = int(os.environ.get("NOTES_PORT", "8080"))
BIND = os.environ.get("NOTES_BIND", "0.0.0.0")

def db():
    c = sqlite3.connect(DB)
    c.execute("CREATE TABLE IF NOT EXISTS notes(id INTEGER PRIMARY KEY, body TEXT)")
    return c

db().close()

class H(BaseHTTPRequestHandler):
    def reply(self, code, body, ctype="text/plain"):
        b = body.encode()
        self.send_response(code); self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        if self.path == "/health":
            return self.reply(200, "ok\n")
        if self.path == "/version":
            return self.reply(200, VERSION + "\n")
        if self.path == "/notes":
            with db() as c:
                rows = [r[0] for r in c.execute("SELECT body FROM notes ORDER BY id")]
            return self.reply(200, json.dumps(rows), "application/json")
        self.reply(404, "not found\n")

    def do_POST(self):
        if self.path != "/notes":
            return self.reply(404, "not found\n")
        n = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(n).decode()
        with db() as c:
            c.execute("INSERT INTO notes(body) VALUES(?)", (body,))
        self.reply(201, "created\n")

    def log_message(self, fmt, *a):
        sys.stderr.write("notes: " + (fmt % a) + "\n")

print(f"notes {VERSION} listening on {BIND}:{PORT}", flush=True)
ThreadingHTTPServer((BIND, PORT), H).serve_forever()
PY
  printf '# notes\n\nSettings (environment): NOTES_DB (required), NOTES_PORT (default 8080), NOTES_BIND (default 0.0.0.0).\nEndpoints: GET /health, GET /version, GET /notes, POST /notes (body = note text).\n' > README.md
  sed -e 's/VERSION = "1.2.0"/VERSION = "1.1.0"/' -e 's/INSERT INTO notes(body)/INSERT INTO note(body)/' notes.py > /tmp/v11.py
  cp notes.py /tmp/v12.py; cp /tmp/v11.py notes.py
  git add .; git commit -qm "notes 1.1.0"; git tag v1.1.0
  cp /tmp/v12.py notes.py; git commit -qam "fix POST /notes table name; release 1.2.0"; git tag v1.2.0
  printf '\ndef metrics(:  # WIP\n    pass\n' >> notes.py; git commit -qam "WIP: metrics endpoint"
  git clone -q --bare $src /srv/git/notes.git; chmod -R a+rX /srv/git
  rm -rf $src /tmp/v11.py /tmp/v12.py; cd /
  git -C /srv/git/notes.git show v1.2.0:notes.py | md5sum | cut -d' ' -f1 > /root/.sad/v12.md5
}
check() {
  milestone "1. Accounts & data"
  need "user 'notes' exists" getent passwd notes
  need "notes cannot log in" bash -c 'case "$(getent passwd notes | cut -d: -f7)" in /usr/sbin/nologin|/sbin/nologin|/bin/false|/usr/bin/false) true;; *) false;; esac'
  need "/var/lib/notes is notes:notes 750" bash -c '[ "$(stat -c "%U:%G %a" /var/lib/notes)" = "notes:notes 750" ]'

  milestone "2. Code"
  need "/opt/notes/notes.py is release v1.2.0" bash -c '[ "$(md5sum < /opt/notes/notes.py | cut -d" " -f1)" = "$(cat /root/.sad/v12.md5)" ]'

  milestone "3. Configuration"
  local env=/etc/notes/notes.env
  need "$env has the three settings" bash -c "grep -qx 'NOTES_PORT=8085' $env && grep -qx 'NOTES_DB=/var/lib/notes/notes.db' $env && grep -qx 'NOTES_BIND=127.0.0.1' $env"
  need "$env is root:notes 640" bash -c "[ \"\$(stat -c '%U:%G %a' $env)\" = 'root:notes 640' ]"

  milestone "4. Service"
  need "notes.service enabled" systemctl is-enabled notes
  need "notes.service active" systemctl is-active notes
  need "runs as user notes" bash -c '[ "$(ps -o user= -p "$(systemctl show -p MainPID --value notes)")" = notes ]'
  need "listens on 127.0.0.1:8085 only" bash -c 'ss -Hltn "sport = :8085" | grep -q "127.0.0.1:8085" && ! ss -Hltn "sport = :8085" | grep -qE "(0\.0\.0\.0|\*|\[::\]):8085"'
  need "health endpoint answers" bash -c '[ "$(curl -s --max-time 3 http://127.0.0.1:8085/health)" = ok ]'
  local pid; pid=$(systemctl show -p MainPID --value notes)
  if [ -n "$pid" ] && [ "$pid" != 0 ]; then
    kill -9 "$pid" 2>/dev/null
    need "recovers within 5s after kill -9" bash -c 'for i in $(seq 1 25); do p=$(systemctl show -p MainPID --value notes); [ "$p" != 0 ] && [ "$p" != '"$pid"' ] && curl -s --max-time 1 http://127.0.0.1:8085/health | grep -q ok && exit 0; sleep 0.2; done; exit 1'
  else bad "recovers within 5s after kill -9 (service not running)"; fi

  milestone "5. Reverse proxy & TLS"
  need "http redirects to https (301, same path)" bash -c 'h=$(curl -sI --max-time 3 http://localhost/abc?x=1); echo "$h" | head -1 | grep -q " 301" && echo "$h" | grep -qi "^location: https://localhost/abc?x=1"'
  need "certificate SAN includes notes.local" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 -servername notes.local 2>/dev/null | openssl x509 -noout -ext subjectAltName 2>/dev/null | grep -q "DNS:notes.local"'
  need "https://localhost/version shows 1.2.0" bash -c '[ "$(curl -sk --max-time 3 https://localhost/version)" = 1.2.0 ]'
  local note="check-$RANDOM$RANDOM"
  need "POST /notes stores a note through the proxy" bash -c "curl -sk --max-time 3 -X POST --data '$note' https://localhost/notes >/dev/null && curl -sk --max-time 3 https://localhost/notes | grep -q '$note'"
  need "note persisted in /var/lib/notes/notes.db" bash -c "sqlite3 /var/lib/notes/notes.db 'select body from notes' | grep -q '$note'"
  need "access log at /var/log/nginx/notes.access.log" bash -c 'sleep 0.3; grep -q "/version" /var/log/nginx/notes.access.log'

  milestone "6. Backups"
  need "notes-backup.timer enabled and active" bash -c 'systemctl is-enabled notes-backup.timer && systemctl is-active notes-backup.timer'
  need "timer runs daily" bash -c 'systemctl cat notes-backup.timer | grep -qiE "^OnCalendar=(daily|\*-\*-\* 0?0:00(:00)?)"'
  local f=/var/backups/notes/notes-$(date +%F).tar.gz; rm -f "$f"
  need "notes-backup.service creates today's archive with notes.db" bash -c "timeout 20 systemctl start notes-backup.service && tar tzf $f | grep -qx 'notes.db'"
}
solve() {
  useradd --system --shell /usr/sbin/nologin --no-create-home notes
  install -d -o notes -g notes -m 750 /var/lib/notes
  git clone -q /srv/git/notes.git /opt/notes && git -C /opt/notes -c advice.detachedHead=false checkout -q v1.2.0
  mkdir -p /etc/notes
  printf 'NOTES_PORT=8085\nNOTES_DB=/var/lib/notes/notes.db\nNOTES_BIND=127.0.0.1\n' > /etc/notes/notes.env
  chown root:notes /etc/notes/notes.env; chmod 640 /etc/notes/notes.env
  cat > /etc/systemd/system/notes.service <<'U'
[Unit]
Description=notes web service
After=network.target
[Service]
User=notes
Group=notes
EnvironmentFile=/etc/notes/notes.env
ExecStart=/usr/bin/python3 /opt/notes/notes.py
Restart=always
RestartSec=1
[Install]
WantedBy=multi-user.target
U
  mkdir -p /etc/nginx/tls
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=notes.local \
    -addext "subjectAltName=DNS:notes.local,DNS:localhost" \
    -keyout /etc/nginx/tls/notes.key -out /etc/nginx/tls/notes.crt 2>/dev/null
  chmod 600 /etc/nginx/tls/notes.key
  rm -f /etc/nginx/sites-enabled/default
  cat > /etc/nginx/sites-available/notes <<'N'
server { listen 80 default_server; return 301 https://$host$request_uri; }
server {
  listen 443 ssl default_server;
  server_name notes.local localhost;
  ssl_certificate /etc/nginx/tls/notes.crt;
  ssl_certificate_key /etc/nginx/tls/notes.key;
  access_log /var/log/nginx/notes.access.log;
  location / { proxy_pass http://127.0.0.1:8085; proxy_set_header Host $host; proxy_set_header X-Forwarded-Proto https; }
}
N
  ln -sf /etc/nginx/sites-available/notes /etc/nginx/sites-enabled/notes
  cat > /etc/systemd/system/notes-backup.service <<'U'
[Unit]
Description=Back up notes data
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'mkdir -p /var/backups/notes && tar czf /var/backups/notes/notes-$(date +%%F).tar.gz -C /var/lib/notes notes.db'
U
  printf '[Unit]\nDescription=Daily notes backup\n[Timer]\nOnCalendar=daily\nPersistent=true\n[Install]\nWantedBy=timers.target\n' > /etc/systemd/system/notes-backup.timer
  systemctl daemon-reload
  systemctl enable --now notes notes-backup.timer
  systemctl enable nginx; systemctl restart nginx
  sleep 1.5
}
