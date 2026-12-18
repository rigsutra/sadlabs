ID=nx05; TOPIC=networking-advanced; LEVEL=medium; TYPE=investigate; TIME=20
TITLE="What did the client send, and where?"
DESC="Someone captured traffic from a client talking to several plain-HTTP services on one server
(10.40.0.2). The capture is /home/admin/capture.pcap. Exactly one request carried an
'Authorization' header. Packets are not encrypted, so you can read them.

Task: find the destination TCP port of that request and the credential value. Write one line in
/home/admin/mysolution:   <port> <value after 'Authorization: Bearer '>

Example format: 8080 abc123

Check: sadcheck"
HINTS=("tcpdump -nn -r /home/admin/capture.pcap | head shows the conversation; add -A to print payloads as ASCII.",
       "Filter: tcpdump -nn -A -r /home/admin/capture.pcap 'tcp[((tcp[12]&0xf0)>>2):4] = 0x47455420' prints only HTTP GET packets. Or just grep the -A output for Authorization and look a few lines up for the packet header (it shows 'IP client.port > server.PORT').")
SOLUTION="tcpdump -nn -A -r /home/admin/capture.pcap | grep -B12 Authorization : the packet header line reads 'IP 10.40.0.1.xxxxx > 10.40.0.2.<PORT>' and the header is 'Authorization: Bearer <token>'. Lesson: plain HTTP exposes credentials to anyone on the path; use TLS."
setup() {
  for n in cl sv; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
  ip link add p0 type veth peer name p1; ip link set p0 netns cl; ip link set p1 netns sv
  ip -n cl addr add 10.40.0.1/24 dev p0; ip -n cl link set p0 up
  ip -n sv addr add 10.40.0.2/24 dev p1; ip -n sv link set p1 up
  local pa=$((3000 + RANDOM % 1000)) pb=$((5000 + RANDOM % 1000)) pc=$((7000 + RANDOM % 1000))
  local tok; tok=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  mkdir -p /opt/nx; cat > /opt/nx/sink.py <<'PY'
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(b"ok\n")
    def log_message(self, *a): pass
HTTPServer(("0.0.0.0", int(sys.argv[1])), H).serve_forever()
PY
  local ports="80 $pa $pb $pc" p
  for p in $ports; do ip netns exec sv setsid python3 /opt/nx/sink.py $p >/dev/null 2>&1 & done
  sleep 1
  ip netns exec cl tcpdump -U -Z root -ni p0 -w /tmp/nx05.pcap >/dev/null 2>&1 &
  sleep 1
  local tgt; tgt=$pb
  ip netns exec cl curl -s -m3 -o /dev/null -H "X-Trace-Token: $(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')" http://10.40.0.2:80/
  ip netns exec cl curl -s -m3 -o /dev/null -H "Cookie: theme=dark" http://10.40.0.2:$pa/
  ip netns exec cl curl -s -m3 -o /dev/null -H "Authorization: Bearer $tok" http://10.40.0.2:$tgt/api/v1/items
  ip netns exec cl curl -s -m3 -o /dev/null -H "X-Api-Version: 2" http://10.40.0.2:$pc/health
  sleep 1
  pkill -INT -f '[t]cpdump -U -Z root' ; sleep 1
  cp /tmp/nx05.pcap /home/admin/capture.pcap; chown admin: /home/admin/capture.pcap; rm -f /tmp/nx05.pcap
  pkill -f '[s]ink.py'
  ip netns del cl; ip netns del sv
  expect "$tgt $tok"
}
check() { check_answer; }
solve() { cat "$SAD/expected" > "$ANSWER"; }
