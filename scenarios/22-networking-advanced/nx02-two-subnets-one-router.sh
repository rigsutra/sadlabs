ID=nx02; TOPIC=networking-advanced; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Two subnets and a router that does not route"
DESC="A small lab network is built from network namespaces (each one is a 'host'; run commands in
one with  ip netns exec <host> <command> ). Layout:

   [ web1 10.1.0.10/24 ] ---- [ gw  10.1.0.1 | 10.2.0.1 ] ---- [ web2 10.2.0.10/24 ]

Both web1 and web2 serve HTTP on port 80. Neither can reach the other.

Task: make web1 and web2 reach each other (ping and curl on port 80, both directions). Do not
change the addresses.

Check: sadcheck"
HINTS=("Trace it hop by hop: ping the gateway from each host first, then the far host. 'ip -n web1 route' shows the routes.",
       "Two separate problems: one host has no route to the other subnet, and the router has to be willing to forward packets between its interfaces: 'ip netns exec gw sysctl net.ipv4.ip_forward'.")
SOLUTION="web1 has no default route: ip -n web1 route add default via 10.1.0.1. gw has net.ipv4.ip_forward=0: ip netns exec gw sysctl -w net.ipv4.ip_forward=1 (persist with a file in /etc/sysctl.d/ on a real router)."
nxweb() { # nxweb <ns> <port> <name>: tiny HTTP server inside a namespace; replies "<name> sees <client-ip>"
  mkdir -p /opt/nx; cat > /opt/nx/web.py <<'PY'
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
name = sys.argv[2]
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers()
        self.wfile.write(("%s sees %s\n" % (name, self.client_address[0])).encode())
    def log_message(self, *a): pass
HTTPServer(("0.0.0.0", int(sys.argv[1])), H).serve_forever()
PY
  ip netns exec "$1" setsid python3 /opt/nx/web.py "$2" "$3" >/dev/null 2>&1 &
}
setup() {
  for n in web1 web2 gw; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
  ip link add w1 type veth peer name g1; ip link set w1 netns web1; ip link set g1 netns gw
  ip link add w2 type veth peer name g2; ip link set w2 netns web2; ip link set g2 netns gw
  ip -n web1 addr add 10.1.0.10/24 dev w1; ip -n web1 link set w1 up
  ip -n web2 addr add 10.2.0.10/24 dev w2; ip -n web2 link set w2 up
  ip -n gw addr add 10.1.0.1/24 dev g1; ip -n gw addr add 10.2.0.1/24 dev g2
  ip -n gw link set g1 up; ip -n gw link set g2 up
  ip -n web2 route add default via 10.2.0.1
  ip netns exec gw sysctl -qw net.ipv4.ip_forward=0
  nxweb web1 80 web1; nxweb web2 80 web2
  sleep 1
}
check() {
  need "web1 reaches its gateway" ip netns exec web1 ping -c1 -W2 10.1.0.1
  need "web2 reaches its gateway" ip netns exec web2 ping -c1 -W2 10.2.0.1
  need "web1 can ping web2" ip netns exec web1 ping -c1 -W2 10.2.0.10
  need "web2 can ping web1" ip netns exec web2 ping -c1 -W2 10.1.0.10
  need "web1 can curl web2:80" bash -c 'ip netns exec web1 curl -s --max-time 3 http://10.2.0.10/ | grep -q web2'
  need "web2 can curl web1:80" bash -c 'ip netns exec web2 curl -s --max-time 3 http://10.1.0.10/ | grep -q web1'
  need "addresses unchanged" bash -c "ip -n web1 -4 -o a show dev w1 | grep -q 10.1.0.10/24 && ip -n web2 -4 -o a show dev w2 | grep -q 10.2.0.10/24"
}
solve() { ip -n web1 route add default via 10.1.0.1; ip netns exec gw sysctl -qw net.ipv4.ip_forward=1; }
