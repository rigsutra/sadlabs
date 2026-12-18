# Networking, DNS, Firewalls & SSH

> Why it matters: "it works locally but nobody can reach it" is a daily ticket; you need to test each layer (name, route, port, firewall, service) in order.

## Concepts

### Think in layers
A request to `http://api.internal:8000/` passes through: name resolution, routing, firewall, a listening socket, then the application. Test each layer separately and the failing one reveals itself.

```bash
getent hosts api.internal        # name -> IP (uses the real resolver order)
ip addr; ip route                # our addresses and routes
ss -ltnp                         # what is listening, and on which address
curl -v http://host:8000/        # full HTTP exchange
```

### Name resolution
Order is set by `/etc/nsswitch.conf` (`hosts: files dns`): `/etc/hosts` first, then DNS servers in `/etc/resolv.conf`. `getent hosts` follows this order; `dig` and `nslookup` query DNS only and will not see `/etc/hosts`. A name that `dig` resolves but `curl` cannot points to the local resolver configuration. On Debian 12, `/etc/resolv.conf` may be managed by systemd-resolved or a DHCP client, and a hosts entry is the simplest local override.

### Listening and bind addresses
A server chooses an address to bind: `127.0.0.1` (loopback only), a specific IP, or `0.0.0.0` / `::` (all interfaces). `ss -ltn` shows the local address column. "Works on localhost, refused from the network" means a loopback-only bind. Failures differ:
- connection refused: reached the host but nothing is listening there (or a reject rule);
- timeout / hang: packets dropped, usually a firewall;
- no route / unresolved: routing or DNS.

### Firewalls
Linux filters packets in netfilter, managed with `iptables` (legacy and nft backends) or `nft`; `ufw` is a front end. Rules are evaluated top to bottom per chain; the first match wins, otherwise the chain's default policy applies. Order matters: an `ACCEPT` placed after a `DROP` never matches.

```bash
iptables -L INPUT -n --line-numbers
iptables -I INPUT 1 -p tcp --dport 8080 -j ACCEPT   # insert at top
iptables -D INPUT 3                                  # delete rule 3
nft list ruleset
```
Open only what you need and leave deliberately blocked ports alone. Rules are lost on reboot unless persisted (for example with `iptables-persistent`/`netfilter-persistent` or nftables config).

### SSH key authentication
Client has a private key; server lists the matching public key in `~/.ssh/authorized_keys`. sshd with `StrictModes yes` refuses keys if permissions are too open: the home directory must not be group/world-writable, `~/.ssh` should be `700`, `authorized_keys` `600`, owned by the user.

```bash
ssh -vvv -i ~/.ssh/id_ed25519 user@host    # client-side reasons
journalctl -u ssh -n 30                    # server-side reasons
sshd -T | grep -i -E 'pubkey|strict'       # effective config
```
Server log lines such as "Authentication refused: bad ownership or modes" name the cause directly. Reload sshd after config edits (`systemctl reload ssh`) and test with a second session open before closing the first.

### Finding what talks on the network
`ss -tnp` lists established connections with owning PIDs; `ss -tnp state established '( dport = :4444 )'`. Trace the PID to its binary or script with `ls -l /proc/<pid>/exe` and `cat /proc/<pid>/cmdline`, and the parent with `ps -o ppid`. `tcpdump -ni any port 4444` shows packets as they happen.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `ip addr` / `ip route` | addresses and routes | `ip -br a` |
| `ss` | sockets and owners | `ss -tlnp` |
| `curl` | HTTP client, debug | `curl -sv http://localhost:8080/` |
| `getent hosts` | resolve like apps do | `getent hosts api.internal` |
| `dig` | DNS query | `dig +short example.com` |
| `ping` / `traceroute` | reachability, path | `ping -c3 10.0.0.1` |
| `iptables` / `nft` | packet filter | `iptables -L -n -v` |
| `ssh -v` | debug SSH client | `ssh -vvv host` |
| `tcpdump` | packet capture | `tcpdump -ni any port 53` |
| `nc` | test ports | `nc -zv host 8080` |

## Common failure patterns

- `Could not resolve host` or long hang before failure → resolver config or hosts entry wrong → `getent hosts`, `/etc/nsswitch.conf`, `/etc/resolv.conf`, `/etc/hosts`.
- Timeout though `ss` shows a listener → packets dropped by a firewall rule → `iptables -L -n --line-numbers`, check rule order and policy.
- Connection refused from outside but fine locally → bound to 127.0.0.1 → `ss -ltn`, service config.
- SSH asks for a password despite a key → permissions/ownership on home or `.ssh`, wrong key, `PubkeyAuthentication no` → `ssh -v`, sshd log.
- Unknown outbound connections → malware or forgotten job → `ss -tnp`, `/proc/<pid>/exe`, cron and unit lists.
- Works by IP, fails by name → DNS only → compare `dig` and `getent`.
- Works for root, not for users → firewall owner match or file permissions rather than the network.

## Troubleshooting method

1. Define the path: client, name, IP, port, protocol.
2. Resolve the name with `getent hosts`; fix resolution before anything else.
3. Check the server side: is it listening (`ss -ltnp`) on the address the client uses?
4. Test from the same host, then from a second host: `curl -v`.
5. Look at firewall rules and counters; remember order and default policy.
6. Read logs on both ends (`journalctl -u`), use `tcpdump` as the final arbiter.
7. Make one change at a time and re-test.

## Practice

- `nw03` Works on localhost, not from the network — compare bind address and client address
- `nw01` It's always DNS (or is it?) — follow name resolution step by step
- `nw02` Connection timed out (but the service is listening) — read and order firewall rules
- `nw05` Mystery outbound connections — trace a connection back to its source
- `nw04` SSH keeps asking for a password — debug key authentication from both ends

## Going further

- [ip(8)](https://man7.org/linux/man-pages/man8/ip.8.html) and [ss(8)](https://man7.org/linux/man-pages/man8/ss.8.html)
- [nsswitch.conf(5)](https://man7.org/linux/man-pages/man5/nsswitch.conf.5.html)
- [sshd_config(5)](https://man7.org/linux/man-pages/man5/sshd_config.5.html)
- [Debian Reference: network setup](https://www.debian.org/doc/manuals/debian-reference/ch05.en.html)
- [Debian wiki: nftables](https://wiki.debian.org/nftables)
- [curl documentation](https://curl.se/docs/)
