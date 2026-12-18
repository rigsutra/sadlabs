ID=pf01; TOPIC=performance; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Too many open files: indexer.service"
DESC="indexer.service (installed by a package in /lib/systemd/system) keeps a few
thousand files open while it works. It dies at startup with an EMFILE error.

Task: make indexer.service run (http://localhost:8101 answers 'indexer ok').
Do NOT modify /lib/systemd/system/indexer.service. Use the systemd way to
override vendor units.

Check: sadcheck"
HINTS=("journalctl -u indexer shows the error. Then look at the limits the running (or last) process gets: /proc/<pid>/limits, or 'systemctl show indexer -p LimitNOFILE'."
       "Limits for services come from the unit, not from /etc/security/limits.conf. 'systemctl edit indexer' and set a LimitNOFILE= directive, then restart.")
SOLUTION="The service opens ~3000 files but its unit caps open files at 1024 (LimitNOFILE=1024), so open() fails with EMFILE.
systemctl edit indexer   ->   [Service]
                              LimitNOFILE=8192
Then: systemctl restart indexer (reset-failed first if needed). Verify with grep 'open files' /proc/\$(systemctl show -p MainPID --value indexer)/limits."
setup() {
  mkdir -p /opt/indexer
  cat > /opt/indexer/server.py <<'PY'
import os, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
held = []
try:
    for i in range(3000):
        held.append(os.open("/dev/null", os.O_RDONLY))
except OSError as e:
    print("FATAL: cannot open segment %d: %s" % (i, e), file=sys.stderr); sys.exit(1)
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"indexer ok\n")
HTTPServer(("127.0.0.1", 8101), H).serve_forever()
PY
  cat > /lib/systemd/system/indexer.service <<'U'
[Unit]
Description=Search indexer
[Service]
ExecStart=/usr/bin/python3 /opt/indexer/server.py
LimitNOFILE=1024
Restart=on-failure
RestartSec=2
StartLimitIntervalSec=30
StartLimitBurst=3
[Install]
WantedBy=multi-user.target
U
  md5sum /lib/systemd/system/indexer.service > /root/.sad/unit.md5
  systemctl daemon-reload; systemctl enable indexer 2>/dev/null; systemctl start indexer --no-block; sleep 8
}
check() {
  need "vendor unit file unchanged" md5sum -c --quiet /root/.sad/unit.md5
  need "a drop-in override exists" bash -c 'ls /etc/systemd/system/indexer.service.d/*.conf'
  need "indexer.service active" systemctl is-active indexer
  need "answers 'indexer ok'" bash -c 'curl -s localhost:8101 | grep -q "indexer ok"'
  need "running process has a high enough open-files limit" bash -c 'p=$(systemctl show -p MainPID --value indexer); [ "$p" != 0 ] && [ "$(awk "/open files/{print \$4}" /proc/$p/limits)" -ge 3100 ]'
}
solve() { mkdir -p /etc/systemd/system/indexer.service.d; printf '[Service]\nLimitNOFILE=8192\n' > /etc/systemd/system/indexer.service.d/override.conf; systemctl daemon-reload; systemctl reset-failed indexer; systemctl restart indexer; sleep 2; }
