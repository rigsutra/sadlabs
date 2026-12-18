ID=nx06; TOPIC=networking-advanced; LEVEL=medium; TYPE=fix; TIME=25
TITLE="The packet arrives, the reply goes the other way"
DESC="A lab built from network namespaces (run commands in a host with ip netns exec <host> <command>).
Host 'srv' has two links to host 'cli':

   cli 10.60.1.2 ===link A=== 10.60.1.1 srv
   cli 10.60.2.2 ===link B=== 10.60.2.1 srv        (srv runs a web server on port 80)

'cli' also owns the service address 10.60.3.5 (on its loopback), and its traffic from that address
goes out over link B. Clients using the plain link addresses work; but

   ip netns exec cli curl --interface 10.60.3.5 http://10.60.2.1/

times out, although srv is up and the cable is fine.

Task: make that command succeed, without removing link A and without turning the web server off.

Check: sadcheck"
HINTS=("Capture on srv's link B: 'ip netns exec srv tcpdump -ni sb2 icmp or tcp port 80' while you test. Does srv ever answer? Then look at counters: 'ip netns exec srv nstat -az | grep -i ReversePath'.",
       "The kernel drops packets whose source address would be routed back out a DIFFERENT interface (strict reverse-path filtering). Compare 'ip netns exec srv ip route get 10.60.3.5 from 10.60.2.1' and 'sysctl net.ipv4.conf.all.rp_filter / net.ipv4.conf.sb2.rp_filter' in srv (the higher of 'all' and the interface wins).")
SOLUTION="srv has a route for 10.60.3.5 via link A (10.60.1.2) but packets from that source arrive on link B, and rp_filter=1 (strict) drops them. Either make the routing symmetric (ip netns exec srv ip route replace 10.60.3.5 via 10.60.2.2 dev sb2) or relax the filter to loose mode (ip netns exec srv sysctl -w net.ipv4.conf.all.rp_filter=2 and net.ipv4.conf.sb2.rp_filter=2). Persist with /etc/sysctl.d on a real host."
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
  for n in cli srv; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
  ip link add ca type veth peer name sa; ip link set ca netns cli; ip link set sa netns srv
  ip link add cb type veth peer name sb2; ip link set cb netns cli; ip link set sb2 netns srv
  ip -n cli addr add 10.60.1.2/24 dev ca; ip -n cli addr add 10.60.2.2/24 dev cb; ip -n cli addr add 10.60.3.5/32 dev lo
  ip -n srv addr add 10.60.1.1/24 dev sa; ip -n srv addr add 10.60.2.1/24 dev sb2
  for d in ca cb; do ip -n cli link set $d up; done; for d in sa sb2; do ip -n srv link set $d up; done
  ip -n srv route add 10.60.3.5/32 via 10.60.1.2 dev sa
  for v in all default ca cb; do ip netns exec cli sysctl -qw net.ipv4.conf.$v.rp_filter=0; done
  for v in all default sa sb2; do ip netns exec srv sysctl -qw net.ipv4.conf.$v.rp_filter=1; done
  nxweb srv 80 srv
  sleep 1
}
check() {
  need "link A works (10.60.1.2 -> srv)" bash -c 'ip netns exec cli curl -s --max-time 3 --interface 10.60.1.2 http://10.60.1.1/ | grep -q "^srv"'
  need "link B works (10.60.2.2 -> srv)" bash -c 'ip netns exec cli curl -s --max-time 3 --interface 10.60.2.2 http://10.60.2.1/ | grep -q "^srv"'
  need "service address 10.60.3.5 -> srv over link B works" bash -c 'ip netns exec cli curl -s --max-time 3 --interface 10.60.3.5 http://10.60.2.1/ | grep -q "sees 10.60.3.5"'
  need "service address 10.60.3.5 can ping srv" ip netns exec cli ping -c1 -W2 -I 10.60.3.5 10.60.2.1
  need "link A still up" bash -c 'ip -n srv link show sa | grep -q "state UP" && ip -n cli link show ca | grep -q "state UP"'
  need "web server still running on srv" bash -c 'ip netns exec srv ss -Hltn "sport = :80" | grep -q .'
}
solve() { ip netns exec srv sysctl -qw net.ipv4.conf.all.rp_filter=2 net.ipv4.conf.sb2.rp_filter=2; }
