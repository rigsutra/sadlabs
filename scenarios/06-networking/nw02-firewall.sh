ID=nw02; TOPIC=networking; LEVEL=medium; TYPE=fix; TIME=15
TITLE="Connection timed out (but the service is listening)"
DESC="The web app listens on port 8080 (ss -ltn confirms), yet 'curl localhost:8080'
hangs until it times out. Port 9999 is an internal admin port that must stay
blocked.

Task: allow traffic to port 8080 while port 9999 stays blocked.

Check: sadcheck"
HINTS=("A hang (not 'connection refused') usually means packets are DROPped. List rules: iptables -L -n -v --line-numbers"
       "Rules can live in custom chains that INPUT jumps to.")
SOLUTION="iptables -L -n -v shows INPUT -> SECURITY chain with 'multiport dports 8080,9999 DROP'.
Replace it: iptables -F SECURITY; iptables -A SECURITY -p tcp --dport 9999 -j DROP
(Persist with iptables-save > /etc/iptables/rules.v4 on a real server.)
REJECT gives 'connection refused'; DROP gives a timeout."
setup() {
  systemd-run --unit=web python3 -m http.server 8080 --directory /tmp >/dev/null
  systemd-run --unit=admin-port python3 -m http.server 9999 --directory /tmp >/dev/null
  iptables -N SECURITY
  iptables -A INPUT -p icmp -j ACCEPT
  iptables -A INPUT -j SECURITY
  iptables -A SECURITY -p tcp -m multiport --dports 8080,9999 -j DROP
  sleep 1
}
check() {
  need "port 8080 reachable" curl -s --max-time 3 -o /dev/null http://127.0.0.1:8080/
  need "port 9999 still blocked" bash -c '! curl -s --max-time 2 -o /dev/null http://127.0.0.1:9999/'
  need "admin-port service still running" systemctl is-active admin-port
}
solve() { iptables -F SECURITY; iptables -A SECURITY -p tcp --dport 9999 -j DROP; }
