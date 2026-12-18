ID=nx01; TOPIC=networking-advanced; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Same cable, different worlds"
DESC="This server hosts a tiny lab network built from network namespaces: each namespace is a
'host'. Hosts 'alpha' and 'beta' are plugged into the same virtual cable (veth pair), and each runs
a web server on port 80. Run a command inside a host with:  ip netns exec alpha <command>
(for example: ip netns exec alpha ip addr). Yet alpha and beta cannot talk to each other.

Task 1: fix the addressing of beta (do not touch alpha) so that both hosts can ping each other and
curl each other's port 80.
Task 2: read /home/admin/cidr-question.txt and put the answer in /home/admin/mysolution
(first line the number, second line the broadcast address).

Check: sadcheck"
HINTS=("Compare 'ip -n alpha -br a' and 'ip -n beta -br a'. Work out which addresses each prefix length puts in the same subnet.",
       "'ip addr' on beta shows a prefix that is too long, so alpha's address is not 'on-link' for beta. Replace it with 'ip -n beta addr replace ...' (or del + add).",
       "usable hosts = 2^(32-prefix) - 2. Broadcast = last address of the subnet (all host bits 1). 'python3 -c \"import ipaddress as i; print(i.ip_network('1.2.3.4/24', strict=False))\"' helps.")
SOLUTION="beta has 10.20.0.70/26: its subnet is 10.20.0.64-127, so alpha (10.20.0.10) is not on its link and beta has no route to it. Fix: ip -n beta addr replace 10.20.0.70/24 dev vb (or del the old address, add a /24). Then ping and curl work both ways.
CIDR: usable = 2^(32-P)-2; broadcast = network address + 2^(32-P) - 1."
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
  ip netns del alpha 2>/dev/null; ip netns del beta 2>/dev/null
  ip netns add alpha; ip netns add beta
  ip link add va type veth peer name vb
  ip link set va netns alpha; ip link set vb netns beta
  ip -n alpha addr add 10.20.0.10/24 dev va; ip -n alpha link set va up; ip -n alpha link set lo up
  ip -n beta addr add 10.20.0.70/26 dev vb; ip -n beta link set vb up; ip -n beta link set lo up
  nxweb alpha 80 alpha; nxweb beta 80 beta
  local p=$((20 + RANDOM % 9)) a=$((RANDOM % 256)) b=$((1 + RANDOM % 254))
  local ip="172.16.$a.$b/$p"
  echo "Host $ip is configured on a server. For the subnet it belongs to:
  1. how many usable host addresses does it have?
  2. what is its broadcast address?
Write the number on line 1 and the broadcast address on line 2 of /home/admin/mysolution." > /home/admin/cidr-question.txt
  chown admin: /home/admin/cidr-question.txt
  expect "$(python3 -c "import ipaddress as i; n=i.ip_network('$ip',strict=False); print(n.num_addresses-2); print(n.broadcast_address)")"
  sleep 1
}
check() {
  local bip; bip=$(ip -n beta -4 -o addr show dev vb | awk '{print $4}' | cut -d/ -f1 | grep '^10\.20\.0\.' | head -1)
  need "alpha keeps 10.20.0.10/24" bash -c "ip -n alpha -4 -o addr show dev va | grep -q '10.20.0.10/24'"
  need "beta has an address in 10.20.0.0/24" test -n "$bip"
  need "alpha can ping beta" ip netns exec alpha ping -c1 -W2 "${bip:-10.20.0.70}"
  need "beta can ping alpha" ip netns exec beta ping -c1 -W2 10.20.0.10
  need "alpha can curl beta:80" bash -c "ip netns exec alpha curl -s --max-time 3 http://${bip:-10.20.0.70}/ | grep -q beta"
  need "beta can curl alpha:80" bash -c "ip netns exec beta curl -s --max-time 3 http://10.20.0.10/ | grep -q alpha"
  check_answer
}
solve() {
  ip -n beta addr replace 10.20.0.70/24 dev vb
  ip -n beta addr del 10.20.0.70/26 dev vb 2>/dev/null
  cat "$SAD/expected" > "$ANSWER"
}
