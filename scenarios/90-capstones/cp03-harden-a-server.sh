ID=cp03; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: harden a server before it goes on the internet"
DESC="This server was set up years ago and is about to get a public IP. A security review
found a long list of problems. Fix them all. Clients connect from the network, and the
checker tests the firewall from a separate network namespace, like a real outside client.

1. Team access
   - users 'alice' and 'devon': bash shell, members of a new group 'ops', able to log in
     with the SSH public keys in /home/admin/onboarding/<user>.pub
   - the old account 'legacy' has an EMPTY password: lock it or remove it
2. SSH daemon
   - listen on port 2222 only (nothing on 22)
   - root login disabled, password authentication disabled (keys only)
   - alice and devon can log in with their keys; root's old key must no longer work
3. Privileges
   - members of 'ops' may run systemctl and journalctl as root WITHOUT a password,
     and nothing else as root
4. Firewall (iptables)
   - default policy for INPUT is DROP; loopback and established traffic allowed
   - from outside, only TCP 2222 (ssh), 80 and 443 (nginx) are reachable;
     the metrics endpoint on 9100 must NOT be reachable from outside (it still works locally)
5. Hygiene
   - legacy-ftp.service stopped and disabled
   - no world-writable files in /etc or /usr/local, and no SUID/SGID files in /usr/local
   - passwords expire after at most 90 days for NEW accounts (PASS_MAX_DAYS in /etc/login.defs)

Don't lock yourself out: work on port 2222 before you close 22. Check: sadcheck"
HINTS=("sshd reads /etc/ssh/sshd_config.d/*.conf FIRST, and for most keywords the first value wins. 'sshd -T' prints the effective config; 'sshd -t' validates before you reload."
       "sudoers: %ops ALL=(root) NOPASSWD: /usr/bin/systemctl, /usr/bin/journalctl. Validate with visudo -cf."
       "Firewall order matters: add the ACCEPT rules (lo, ESTABLISHED,RELATED, tcp 2222/80/443) BEFORE 'iptables -P INPUT DROP'. find /etc /usr/local -xdev -type f -perm -o+w ; find /usr/local -perm /6000")
SOLUTION="1. groupadd ops; useradd -m -s /bin/bash -G ops alice (and devon); install keys into ~/.ssh/authorized_keys (700/600, owned by the user)
   passwd -l legacy (or userdel -r legacy)
2. /etc/ssh/sshd_config.d/50-legacy.conf overrides everything (first match wins): delete it, then add e.g. 10-hardening.conf with
   Port 2222 / PermitRootLogin no / PasswordAuthentication no / KbdInteractiveAuthentication no ; sshd -t && systemctl restart ssh
3. echo '%ops ALL=(root) NOPASSWD: /usr/bin/systemctl, /usr/bin/journalctl' > /etc/sudoers.d/ops; chmod 440; visudo -c
4. iptables -A INPUT -i lo -j ACCEPT; -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT; -p tcp -m multiport --dports 2222,80,443 -j ACCEPT;
   iptables -P INPUT DROP   (persist with iptables-save > /etc/iptables/rules.v4 + iptables-persistent on a real host)
5. systemctl disable --now legacy-ftp; chmod o-w on the world-writable files; chmod u-s,g-s the SUID file; PASS_MAX_DAYS 90"
setup() {
  mkdir -p /root/.sad/keys /home/admin/onboarding
  for u in alice devon root; do ssh-keygen -q -t ed25519 -N '' -C "$u@laptop" -f /root/.sad/keys/$u; done
  cp /root/.sad/keys/alice.pub /root/.sad/keys/devon.pub /home/admin/onboarding/; chown -R admin: /home/admin/onboarding
  mkdir -p /root/.ssh; cat /root/.sad/keys/root.pub >> /root/.ssh/authorized_keys; chmod 700 /root/.ssh; chmod 600 /root/.ssh/authorized_keys
  printf 'PermitRootLogin yes\nPasswordAuthentication yes\n' > /etc/ssh/sshd_config.d/50-legacy.conf
  systemctl enable --now ssh 2>/dev/null
  useradd -m -s /bin/bash legacy; passwd -d legacy >/dev/null
  systemctl enable --now nginx 2>/dev/null
  printf '[Unit]\nDescription=node metrics\n[Service]\nExecStart=/usr/bin/python3 -m http.server 9100 --directory /tmp\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/metrics.service
  cat > /usr/local/bin/legacy-ftp <<'PY'
#!/usr/bin/python3
import socket
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("0.0.0.0", 21)); s.listen()
while True:
    c, _ = s.accept(); c.send(b"220 legacy ftpd ready\r\n"); c.close()
PY
  chmod 755 /usr/local/bin/legacy-ftp
  printf '[Unit]\nDescription=Legacy FTP\n[Service]\nExecStart=/usr/local/bin/legacy-ftp\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/legacy-ftp.service
  systemctl daemon-reload; systemctl enable --now metrics legacy-ftp 2>/dev/null
  echo '*/5 * * * * root /usr/local/bin/cleanup.sh' > /etc/cron.d/cleanup; chmod 666 /etc/cron.d/cleanup
  printf '#!/bin/sh\nfind /tmp -mtime +7 -delete\n' > /usr/local/bin/cleanup.sh; chmod 777 /usr/local/bin/cleanup.sh
  cp /usr/bin/bash /usr/local/bin/support-shell; chmod 4755 /usr/local/bin/support-shell
  wait_port 9100
}
# A network namespace acting as an outside client at 10.213.0.2 -> server 10.213.0.1
probe_net() {
  ip netns del probe 2>/dev/null; ip link del sadv0 2>/dev/null
  ip netns add probe && ip link add sadv0 type veth peer name sadv1 && ip link set sadv1 netns probe &&
  ip addr add 10.213.0.1/24 dev sadv0 && ip link set sadv0 up &&
  ip -n probe addr add 10.213.0.2/24 dev sadv1 && ip -n probe link set sadv1 up && ip -n probe link set lo up
}
check() {
  local SSHO="-o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=4 -o LogLevel=ERROR"
  probe_net >/dev/null 2>&1 || bad "could not create the test network"
  milestone "1. Team access"
  need "group ops exists" getent group ops
  for u in alice devon; do
    need "$u: bash shell, in ops" bash -c "[ \"\$(getent passwd $u | cut -d: -f7)\" = /bin/bash ] && id -nG $u | tr ' ' '\n' | grep -qx ops"
  done
  need "legacy has no empty password" bash -c '! getent passwd legacy >/dev/null || [ "$(getent shadow legacy | cut -d: -f2)" != "" ] && [ "$(passwd -S legacy 2>/dev/null | cut -d" " -f2)" != NP ]'

  milestone "2. SSH daemon"
  need "sshd listens on 2222" bash -c 'ss -Hltn "sport = :2222" | grep -q .'
  need "nothing listens on 22" bash -c '! ss -Hltn "sport = :22" | grep -q .'
  need "root login disabled" bash -c 'sshd -T 2>/dev/null | grep -qx "permitrootlogin no"'
  need "password authentication disabled" bash -c 'sshd -T 2>/dev/null | grep -qx "passwordauthentication no"'
  need "alice logs in with her key (from outside, port 2222)" bash -c "ip netns exec probe ssh $SSHO -p 2222 -i /root/.sad/keys/alice alice@10.213.0.1 true"
  need "devon logs in with his key (from outside, port 2222)" bash -c "ip netns exec probe ssh $SSHO -p 2222 -i /root/.sad/keys/devon devon@10.213.0.1 true"
  need "root's old key is refused" bash -c "! ssh $SSHO -p 2222 -i /root/.sad/keys/root root@127.0.0.1 true"

  milestone "3. Privileges"
  need "ops can 'sudo -n systemctl'" sudo -u alice sudo -n systemctl is-system-running
  need "ops can 'sudo -n journalctl'" sudo -u devon sudo -n journalctl -n 1 --no-pager
  need "ops cannot read /etc/shadow via sudo" bash -c '! sudo -u alice sudo -n cat /etc/shadow'
  need "ops cannot get a root shell" bash -c '! sudo -u alice sudo -n -i true && ! sudo -u alice sudo -n bash -c true'
  need "sudoers valid" visudo -c

  milestone "4. Firewall"
  need "INPUT policy is DROP" bash -c 'iptables -S INPUT | grep -qx -- "-P INPUT DROP"'
  need "outside: 80 reachable" ip netns exec probe curl -s -o /dev/null --max-time 3 http://10.213.0.1/
  need "outside: 9100 NOT reachable" bash -c '! ip netns exec probe curl -s -o /dev/null --max-time 2 http://10.213.0.1:9100/'
  need "outside: 21 NOT reachable" bash -c '! ip netns exec probe timeout 3 bash -c "echo > /dev/tcp/10.213.0.1/21"'
  need "locally: 9100 still works" curl -s -o /dev/null --max-time 3 http://127.0.0.1:9100/

  milestone "5. Hygiene"
  need "legacy-ftp stopped" bash -c '! systemctl is-active legacy-ftp'
  need "legacy-ftp disabled" bash -c '! systemctl is-enabled legacy-ftp'
  need "no world-writable files in /etc or /usr/local" bash -c '[ -z "$(find /etc /usr/local -xdev -type f -perm -o+w 2>/dev/null)" ]'
  need "no SUID/SGID files in /usr/local" bash -c '[ -z "$(find /usr/local -xdev -type f -perm /6000 2>/dev/null)" ]'
  need "PASS_MAX_DAYS <= 90" bash -c 'v=$(awk "/^PASS_MAX_DAYS/{print \$2}" /etc/login.defs); [ -n "$v" ] && [ "$v" -le 90 ]'
}
solve() {
  groupadd ops
  for u in alice devon; do
    useradd -m -s /bin/bash -G ops $u
    install -d -m 700 -o $u -g $u /home/$u/.ssh
    install -m 600 -o $u -g $u /home/admin/onboarding/$u.pub /home/$u/.ssh/authorized_keys
  done
  passwd -l legacy >/dev/null
  rm -f /etc/ssh/sshd_config.d/50-legacy.conf
  printf 'Port 2222\nPermitRootLogin no\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' > /etc/ssh/sshd_config.d/10-hardening.conf
  sshd -t && systemctl restart ssh
  echo '%ops ALL=(root) NOPASSWD: /usr/bin/systemctl, /usr/bin/journalctl' > /etc/sudoers.d/ops; chmod 440 /etc/sudoers.d/ops
  iptables -A INPUT -i lo -j ACCEPT
  iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
  iptables -A INPUT -p tcp -m multiport --dports 2222,80,443 -j ACCEPT
  iptables -P INPUT DROP
  systemctl disable --now legacy-ftp
  find /etc /usr/local -xdev -type f -perm -o+w -exec chmod o-w {} +
  find /usr/local -xdev -type f -perm /6000 -exec chmod u-s,g-s {} +
  sed -i 's/^PASS_MAX_DAYS.*/PASS_MAX_DAYS\t90/' /etc/login.defs
  sleep 1
}
