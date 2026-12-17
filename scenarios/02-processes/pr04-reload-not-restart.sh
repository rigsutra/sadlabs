ID=pr04; TOPIC=processes; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Change the config without a restart"
DESC="The 'greeter' service answers on http://localhost:9000 with a greeting read
from /etc/greeter.conf. It holds long-lived connections, so restarting it is
NOT allowed. Its process ID must not change.

Task: make it answer 'hello devops' instead of the current greeting.

Check: sadcheck"
HINTS=("Many daemons re-read their config on a signal. Look at the unit: systemctl cat greeter."
       "ExecReload= tells you what 'systemctl reload' does.")
SOLUTION="Edit /etc/greeter.conf, then 'systemctl reload greeter' (it sends SIGHUP to the main PID).
'kill -HUP \$(systemctl show -p MainPID --value greeter)' does the same. restart = new PID."
setup() {
  mkdir -p /opt/greeter
  echo 'GREETING=hello world' > /etc/greeter.conf
  cat > /opt/greeter/greeter.py <<'PY'
import signal, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
G = {}
def load(*_):
    for l in open("/etc/greeter.conf"):
        if l.startswith("GREETING="): G["g"] = l.split("=",1)[1].strip()
load(); signal.signal(signal.SIGHUP, load)
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write((G["g"]+"\n").encode())
    def log_message(self,*a): pass
ThreadingHTTPServer(("127.0.0.1", 9000), H).serve_forever()
PY
  cat > /etc/systemd/system/greeter.service <<'U'
[Unit]
Description=Greeter
[Service]
ExecStart=/usr/bin/python3 /opt/greeter/greeter.py
ExecReload=/bin/kill -HUP $MAINPID
[Install]
WantedBy=multi-user.target
U
  systemctl daemon-reload; systemctl enable --now greeter 2>/dev/null; sleep 1
  systemctl show -p MainPID --value greeter > /root/.sad/pid
}
check() {
  need "greeter PID unchanged (not restarted)" bash -c '[ "$(systemctl show -p MainPID --value greeter)" = "$(cat /root/.sad/pid)" ]'
  need "answers 'hello devops'" bash -c '[ "$(curl -s localhost:9000)" = "hello devops" ]'
}
solve() { sed -i 's/^GREETING=.*/GREETING=hello devops/' /etc/greeter.conf; systemctl reload greeter; sleep 0.5; }
