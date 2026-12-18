ID=pf04; TOPIC=performance; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Be nice: tame the batch job"
DESC="reports-batch.service crunches numbers all day and steals CPU from
webfront.service, the customer-facing site.

Task: make reports-batch.service run at nice 19 and with a low CPU weight
(CPUWeight=20 or lower) using a systemd drop-in. The process must actually be
running with the new nice value. Do NOT touch or restart webfront.service.

Check: sadcheck"
HINTS=("'systemctl edit reports-batch' lets you add [Service] directives without touching the packaged unit."
       "Nice= and CPUWeight= are the directives. Restart the unit to apply, then 'ps -o pid,ni,args -p \$(systemctl show -p MainPID --value reports-batch)'.")
SOLUTION="systemctl edit reports-batch   ->   [Service]
                                         Nice=19
                                         CPUWeight=10
systemctl restart reports-batch. Check: systemctl show reports-batch -p Nice -p CPUWeight and ps -o ni -p <MainPID>."
setup() {
  mkdir -p /opt/reports
  cat > /opt/reports/crunch.py <<'PY'
import time
while True:
    t = time.time()
    while time.time() - t < 0.3: pass
    time.sleep(0.7)
PY
  cat > /opt/reports/web.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"front ok\n")
HTTPServer(("127.0.0.1", 8102), H).serve_forever()
PY
  printf '[Unit]\nDescription=Nightly report crunching\n[Service]\nExecStart=/usr/bin/python3 /opt/reports/crunch.py\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/reports-batch.service
  printf '[Unit]\nDescription=Customer web front\n[Service]\nExecStart=/usr/bin/python3 /opt/reports/web.py\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/webfront.service
  systemctl daemon-reload; systemctl enable --now reports-batch webfront 2>/dev/null; sleep 2
  systemctl show -p MainPID --value webfront > /root/.sad/webpid
}
check() {
  need "reports-batch has Nice=19" bash -c '[ "$(systemctl show -p Nice --value reports-batch)" = 19 ]'
  need "reports-batch has CPUWeight <= 20" bash -c 'v=$(systemctl show -p CPUWeight --value reports-batch); [[ "$v" =~ ^[0-9]+$ ]] && [ "$v" -le 20 ]'
  need "reports-batch process runs at nice 19" bash -c 'p=$(systemctl show -p MainPID --value reports-batch); [ "$p" != 0 ] && [ "$(ps -o ni= -p $p | tr -d " ")" = 19 ]'
  need "webfront untouched (no drop-in, same PID)" bash -c '! ls /etc/systemd/system/webfront.service.d/*.conf && [ "$(systemctl show -p MainPID --value webfront)" = "$(cat /root/.sad/webpid)" ]'
  need "webfront still answers" bash -c 'curl -s localhost:8102 | grep -q "front ok"'
}
solve() { mkdir -p /etc/systemd/system/reports-batch.service.d; printf '[Service]\nNice=19\nCPUWeight=10\n' > /etc/systemd/system/reports-batch.service.d/override.conf; systemctl daemon-reload; systemctl restart reports-batch; sleep 1; }
