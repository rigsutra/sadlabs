ID=nx03; TOPIC=networking-advanced; LEVEL=medium; TYPE=fix; TIME=25
TITLE="NAT: out to the internet, in to the app"
DESC="A lab built from network namespaces (each is a 'host'; run commands in one with
ip netns exec <host> <command>):

   [ lan 192.168.50.10 ] --- [ edge  192.168.50.1 | 203.0.113.1 ] --- [ inet 203.0.113.50 ]
     private, gateway=edge        router (forwarding is on)          the 'internet'

'inet' has no idea the private 192.168.50.0/24 network exists. 'lan' also runs an internal web app
on port 8080. Requirements, both configured on 'edge':
 1. lan can fetch http://203.0.113.50/ (inet's web server, port 80). The server must see the request
    coming from edge's outside address, not from a private address.
 2. inet can fetch http://203.0.113.1:8080/ and be answered by lan's app (port forward).

Check: sadcheck"
HINTS=("Test first: 'ip netns exec lan curl -m3 http://203.0.113.50/'. Watch the packets: 'ip netns exec inet tcpdump -ni any port 80'. Why can't inet answer a private address?",
       "iptables -t nat: POSTROUTING with -o <outside iface> -j MASQUERADE for outbound; PREROUTING with -p tcp --dport 8080 -j DNAT --to-destination <ip:port> for inbound. 'iptables -t nat -L -n -v' to see them.")
SOLUTION="On edge (ip netns exec edge ...): iptables -t nat -A POSTROUTING -s 192.168.50.0/24 -o e_out -j MASQUERADE ; iptables -t nat -A PREROUTING -i e_out -p tcp --dport 8080 -j DNAT --to-destination 192.168.50.10:8080. Forwarding is already enabled and the FORWARD policy is ACCEPT, so nothing else is needed."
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
  for n in lan edge inet; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
  ip link add l_in type veth peer name e_in; ip link set l_in netns lan; ip link set e_in netns edge
  ip link add e_out type veth peer name i_out; ip link set e_out netns edge; ip link set i_out netns inet
  ip -n lan addr add 192.168.50.10/24 dev l_in; ip -n lan link set l_in up
  ip -n lan route add default via 192.168.50.1
  ip -n edge addr add 192.168.50.1/24 dev e_in; ip -n edge addr add 203.0.113.1/24 dev e_out
  ip -n edge link set e_in up; ip -n edge link set e_out up
  ip -n inet addr add 203.0.113.50/24 dev i_out; ip -n inet link set i_out up
  ip netns exec edge sysctl -qw net.ipv4.ip_forward=1
  nxweb inet 80 inet; nxweb lan 8080 lan-app
  sleep 1
}
check() {
  need "lan can ping its gateway" ip netns exec lan ping -c1 -W2 192.168.50.1
  need "lan can curl inet:80" bash -c 'ip netns exec lan curl -s --max-time 3 http://203.0.113.50/ | grep -q "^inet sees"'
  need "inet sees edge's outside address, not a private one" bash -c 'ip netns exec lan curl -s --max-time 3 http://203.0.113.50/ | grep -q "sees 203.0.113.1$"'
  need "inet can reach the published app on 203.0.113.1:8080" bash -c 'ip netns exec inet curl -s --max-time 3 http://203.0.113.1:8080/ | grep -q "^lan-app"'
  need "edge still forwards" bash -c '[ "$(ip netns exec edge sysctl -n net.ipv4.ip_forward)" = 1 ]'
  need "inet has no route to the private network" bash -c '! ip -n inet route | grep -q 192.168.50'
}
solve() {
  ip netns exec edge iptables -t nat -A POSTROUTING -s 192.168.50.0/24 -o e_out -j MASQUERADE
  ip netns exec edge iptables -t nat -A PREROUTING -i e_out -p tcp --dport 8080 -j DNAT --to-destination 192.168.50.10:8080
}
