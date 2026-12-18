# Networking in Depth

> Why it matters: most "the network is broken" tickets are one wrong address, route, NAT rule or DNS record. If you can follow a packet hop by hop and read it on the wire, you stop guessing and find the broken layer in minutes.

## Concepts

### The layer map
Use the TCP/IP four-layer view, and map the OSI numbers onto it when someone quotes them.

| TCP/IP layer | OSI | examples | tools |
|---|---|---|---|
| Link | 1-2 | Ethernet, MAC, ARP, VLAN | `ip link`, `ip neigh` |
| Internet | 3 | IP, ICMP, routing | `ip addr`, `ip route`, `ping` |
| Transport | 4 | TCP, UDP, ports | `ss`, `nc`, `tcpdump` |
| Application | 5-7 | HTTP, DNS, SSH | `curl`, `dig` |

Debug from the bottom up: link up, address, route, port, application.

### IPv4 addressing and CIDR
An address plus a prefix length (`10.1.2.77/26`) defines a subnet. The prefix says how many leading bits are the network part; the rest are host bits.
- Block size = 2^(32-prefix). A /26 has 64 addresses, a /24 has 256, a /30 has 4.
- Network address = all host bits 0; broadcast = all host bits 1; usable hosts = block size - 2.
- Two hosts are "on the same link" only if each one's prefix says the other is inside its subnet. A wrong prefix on one side gives one-way traffic.

```bash
python3 -c "import ipaddress as i; n=i.ip_network('10.1.2.77/26',strict=False); print(n, n.broadcast_address, n.num_addresses-2)"
```

### ARP and neighbours
On a local link, a host asks "who has 10.1.2.5?" with ARP and caches the answer. `ip neigh` shows entries; `FAILED` or `INCOMPLETE` means nobody answered: wrong subnet, cable, or a filter on layer 2.

### Routing and gateways
The kernel picks the most specific matching route (longest prefix). No match and no default route gives "Network is unreachable". `ip route get <dst>` shows exactly which route, source address and interface will be used. A default gateway must itself be on a directly connected subnet. Replies need a route back too: a missing return route looks like a timeout.

### Forwarding
A Linux host only passes packets between interfaces when `net.ipv4.ip_forward=1`. Without it the host is an endpoint, not a router. The `FORWARD` chain of the firewall can still drop routed traffic.

### NAT
- SNAT / MASQUERADE (`nat` table, `POSTROUTING`): rewrites the source of outbound packets so private hosts can talk to the outside; replies are mapped back by connection tracking.
- DNAT (`nat` table, `PREROUTING`): rewrites the destination so an outside address:port reaches an inside server (port forward).
- NAT needs forwarding on, and the inside host must send its replies back through the NAT box.

### DNS resolution chain
An application calls the resolver library, which follows `/etc/nsswitch.conf` (`files dns`): `/etc/hosts` first, then the servers in `/etc/resolv.conf`. A recursive server caches and asks authoritative servers. Records: `A`/`AAAA` (name to address), `CNAME` (alias to another name, never combined with other records on the same name), `MX`, `TXT`, `PTR` (reverse). Small internal zones are often served by `dnsmasq`.

### Packet capture
`tcpdump` shows packets on an interface and can save them (`-w file.pcap`) for later reading (`-r`). Plain-text protocols reveal their payload with `-A`. Capture on both sides of a router to see where a packet stops.

### MTU
Each link has a maximum packet size (1500 on Ethernet; less under VPNs and tunnels). Too-large packets with "don't fragment" need an ICMP "fragmentation needed" reply; if firewalls eat it, small requests work and big transfers hang. Test with `ping -M do -s <size>` or `tracepath`.

### Reverse-path filtering (rp_filter)
When a packet arrives, the kernel can check that the route back to its source would use the same interface. Strict mode (`1`) drops packets that fail; loose mode (`2`) only requires some route; `0` disables it. With several interfaces and asymmetric routes, strict mode silently drops legitimate traffic. The effective value is the higher of `all` and the per-interface setting.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `ip addr` / `ip -br a` | addresses and link state | `ip -br a` |
| `ip route` / `ip route get` | routing table, chosen path | `ip route get 10.2.0.10` |
| `ip neigh` | ARP / neighbour cache | `ip neigh show` |
| `ip netns` | create/run in network namespaces | `ip netns exec web1 ip a` |
| `ping` | reachability, MTU probe | `ping -c3 -W2 10.1.0.1` |
| `traceroute` / `tracepath` | hop-by-hop path, path MTU | `tracepath 10.2.0.10` |
| `ss` | sockets and listeners | `ss -tlnp` |
| `tcpdump` | capture and read packets | `tcpdump -ni any port 80`, `tcpdump -nn -A -r f.pcap` |
| `dig` / `getent hosts` | DNS only / full resolver chain | `dig +short A app.corp @10.0.0.53` |
| `iptables -t nat` | NAT rules | `iptables -t nat -L -n -v` |
| `sysctl` | kernel network knobs | `sysctl net.ipv4.ip_forward` |

Namespaces are handy test labs: each namespace is an isolated "host", and a namespace with forwarding on is a router. Run anything inside one with `ip netns exec <name> <command>`; per-namespace resolver files live in `/etc/netns/<name>/`.

## Common failure patterns

| symptom | likely cause |
|---|---|
| one side can ping, the other cannot | asymmetric prefix length or missing return route |
| "Network is unreachable" | no route / no default gateway |
| can reach the gateway, not beyond | forwarding disabled, or no route on the far side |
| outbound works only from the router | missing MASQUERADE for the private subnet |
| remote host sees private source addresses and never replies | no SNAT; remote has no route back |
| published port refused or hangs | DNAT rule missing, wrong interface, or FORWARD drop |
| name works with `dig` but not `curl` | `nsswitch.conf` / `/etc/hosts` differs from DNS |
| DNS server up but clients time out | bound to the wrong address, or wrong `nameserver` |
| small requests work, big transfers hang | MTU black hole (ICMP blocked) |
| packets arrive (tcpdump) but no reply | rp_filter or local firewall drop |

## Troubleshooting method
1. State the path: source, destination, every hop in between.
2. Check the local side: link up, address and prefix, `ip route get <dst>`.
3. Ping the next hop, then the next. The first failure marks the broken segment.
4. Check the far side: does it have a route back? Is the service listening (`ss -ltn`)?
5. If the cause is unclear, capture on each side with `tcpdump -ni <if>`. Seen on the inbound side but not leaving? Look at forwarding, NAT, filters, rp_filter.
6. Resolve names last and separately: `getent hosts name`, then `dig` against the server.
7. Change one thing, retest end to end, and persist the fix (sysctl.d, firewall rules, config).

## Practice
Run `./sad list` and look for the networking-advanced topic:
- nx01 addressing and CIDR on a shared link
- nx02 two subnets and a router
- nx03 NAT outbound and port forwarding
- nx04 an internal DNS server
- nx05 reading packets from a capture
- nx06 asymmetric routing and the kernel's filter

## Going further
- `ip rule` and multiple routing tables (policy routing), `ip route` metrics and failover.
- `nft` as the modern replacement for `iptables`; connection tracking with `conntrack -L`.
- VLANs, bridges (`ip link add type bridge`), bonding, and VXLAN overlays.
- IPv6: addressing, neighbour discovery, and dual-stack behaviour.
- `ss -i`, `ethtool`, `mtr`, and Wireshark for deeper analysis.
- Read `man 7 ip` and the kernel's `ip-sysctl` documentation.
