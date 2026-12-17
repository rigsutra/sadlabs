ID=nw03; TOPIC=networking; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Works on localhost, not from the network"
DESC="The 'orders' service works with 'curl localhost:5000', but the load balancer
(which connects to this server's network IP) gets 'connection refused'.

Task: make orders reachable on this server's network IP (hostname -I), port 5000.

Check: sadcheck"
HINTS=("ss -ltnp shows the LOCAL ADDRESS a socket is bound to. 127.0.0.1 = loopback only.")
SOLUTION="ss -ltnp shows 127.0.0.1:5000. The bind address comes from /etc/orders/orders.conf
(BIND=127.0.0.1). Set BIND=0.0.0.0 and 'systemctl restart orders'."
setup() {
  mkdir -p /etc/orders /opt/orders
  echo 'BIND=127.0.0.1' > /etc/orders/orders.conf; echo 'PORT=5000' >> /etc/orders/orders.conf
  cat > /opt/orders/orders.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
c = dict(l.strip().split("=",1) for l in open("/etc/orders/orders.conf") if "=" in l)
class H(BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write(b"orders ok\n")
HTTPServer((c["BIND"], int(c["PORT"])), H).serve_forever()
PY
  printf '[Service]\nExecStart=/usr/bin/python3 /opt/orders/orders.py\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/orders.service
  systemctl daemon-reload; systemctl enable --now orders 2>/dev/null; sleep 1
}
check() {
  local ip; ip=$(hostname -I | awk '{print $1}')
  need "orders answers on $ip:5000" bash -c "curl -s --max-time 3 http://$ip:5000/ | grep -q 'orders ok'"
}
solve() { sed -i 's/^BIND=.*/BIND=0.0.0.0/' /etc/orders/orders.conf; systemctl restart orders; sleep 1; }
