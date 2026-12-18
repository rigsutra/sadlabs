ID=nx04; TOPIC=networking-advanced; LEVEL=medium; TYPE=fix; TIME=25
TITLE="Our own corporate DNS"
DESC="A lab built from network namespaces (run commands in a host with ip netns exec <host> <command>):
'dns' (10.30.0.53) runs dnsmasq as the systemd unit corp-dns, config in /etc/corp-dns/dnsmasq.conf.
'client' (10.30.0.10) is a workstation whose resolver config is /etc/netns/client/resolv.conf
(inside that namespace it appears as /etc/resolv.conf).

The corp zone must answer:
   app.corp  -> 10.30.0.80
   db.corp   -> 10.30.0.90
   www.corp  -> a CNAME (alias) for app.corp

From the client, 'getent hosts app.corp', 'getent hosts db.corp' and 'getent hosts www.corp' must
return the right answers, and 'dig www.corp' must show a real CNAME record. Fix the DNS server and the client.

Check: sadcheck"
HINTS=("Test in layers: 'ip netns exec client cat /etc/resolv.conf', then query the server directly: 'ip netns exec client dig @10.30.0.53 app.corp'. Server logs: journalctl -u corp-dns.",
       "dnsmasq: listen-address / bind-interfaces choose where it answers; host-record=name,ip defines A records; cname=alias,target defines an alias. Apply with 'systemctl restart corp-dns'.")
SOLUTION="Three server bugs in /etc/corp-dns/dnsmasq.conf: listen-address=127.0.0.1 (must include 10.30.0.53), db.corp has the wrong IP (10.30.0.19, want 10.30.0.90), and the alias is missing: add cname=www.corp,app.corp. Then systemctl restart corp-dns. Client bug: /etc/netns/client/resolv.conf points to the wrong server; make it 'nameserver 10.30.0.53'."
setup() {
  for n in dns client; do ip netns del $n 2>/dev/null; ip netns add $n; ip -n $n link set lo up; done
  ip link add d0 type veth peer name c0; ip link set d0 netns dns; ip link set c0 netns client
  ip -n dns addr add 10.30.0.53/24 dev d0; ip -n dns link set d0 up
  ip -n client addr add 10.30.0.10/24 dev c0; ip -n client link set c0 up
  mkdir -p /etc/corp-dns /etc/netns/client
  cat > /etc/corp-dns/dnsmasq.conf <<'CONF'
# corp zone (internal only)
no-resolv
no-hosts
bind-interfaces
listen-address=127.0.0.1
host-record=app.corp,10.30.0.80
host-record=db.corp,10.30.0.19
CONF
  echo "nameserver 10.30.0.1" > /etc/netns/client/resolv.conf
  cat > /etc/systemd/system/corp-dns.service <<'UNIT'
[Unit]
Description=Corporate DNS (dnsmasq in the dns namespace)
[Service]
ExecStart=/usr/bin/ip netns exec dns /usr/sbin/dnsmasq -k --conf-file=/etc/corp-dns/dnsmasq.conf
Restart=on-failure
[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload; systemctl enable --now corp-dns 2>/dev/null
  sleep 1
}
check() {
  need "corp-dns service is running" systemctl is-active corp-dns
  need "dnsmasq answers on 10.30.0.53" bash -c 'ip netns exec client dig +short +time=2 +tries=1 @10.30.0.53 app.corp | grep -qx 10.30.0.80'
  need "client resolver points at 10.30.0.53" bash -c 'grep -qE "^nameserver[[:space:]]+10.30.0.53$" /etc/netns/client/resolv.conf'
  need "client resolves app.corp = 10.30.0.80" bash -c 'ip netns exec client getent hosts app.corp | grep -q "^10.30.0.80 "'
  need "client resolves db.corp = 10.30.0.90" bash -c 'ip netns exec client getent hosts db.corp | grep -q "^10.30.0.90 "'
  need "www.corp resolves to 10.30.0.80" bash -c 'ip netns exec client getent hosts www.corp | grep -q "^10.30.0.80 "'
  need "www.corp is a real CNAME to app.corp" bash -c 'ip netns exec client dig +short +time=2 +tries=1 CNAME www.corp | grep -qx "app.corp."'
}
solve() {
  sed -i 's/^listen-address=.*/listen-address=10.30.0.53/; s/10.30.0.19/10.30.0.90/' /etc/corp-dns/dnsmasq.conf
  echo "cname=www.corp,app.corp" >> /etc/corp-dns/dnsmasq.conf
  echo "nameserver 10.30.0.53" > /etc/netns/client/resolv.conf
  systemctl restart corp-dns; sleep 1
}
