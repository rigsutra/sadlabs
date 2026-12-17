ID=nw04; TOPIC=networking; LEVEL=medium; TYPE=fix; TIME=20
TITLE="SSH keeps asking for a password"
DESC="sshd runs on this box. admin has a key pair in ~/.ssh (id_ed25519) and the
public key is in ~/.ssh/authorized_keys, but key login still fails:

  ssh -i ~/.ssh/id_ed25519 admin@localhost

Task: make key-based SSH login work for admin@localhost (no password).
Don't weaken security: StrictModes must stay on.

Check: sadcheck"
HINTS=("Debug both sides: 'ssh -vvv ...' on the client, and 'journalctl -u ssh' on the server."
       "With StrictModes, sshd refuses keys if the home dir, ~/.ssh or authorized_keys are writable by others. Also grep the whole sshd config: sshd -T | grep -i pubkey")
SOLUTION="1) /etc/ssh/sshd_config.d/10-hardening.conf disables PubkeyAuthentication: set it to yes.
2) /home/admin and ~/.ssh are world-writable (777): chmod 755 ~ (or 750); chmod 700 ~/.ssh;
   chmod 600 ~/.ssh/authorized_keys.  Then systemctl reload ssh.
'sshd -T' prints the effective config; journalctl -u ssh shows 'Authentication refused: bad ownership or modes'."
setup() {
  sudo -u admin mkdir -p /home/admin/.ssh
  sudo -u admin ssh-keygen -q -t ed25519 -N '' -f /home/admin/.ssh/id_ed25519
  sudo -u admin cp /home/admin/.ssh/id_ed25519.pub /home/admin/.ssh/authorized_keys
  echo 'admin:not-the-password-you-want' | chpasswd
  echo 'PubkeyAuthentication no' > /etc/ssh/sshd_config.d/10-hardening.conf
  chmod 777 /home/admin /home/admin/.ssh
  systemctl enable --now ssh 2>/dev/null
}
check() {
  need "StrictModes still on" bash -c 'sshd -T | grep -qi "^strictmodes yes"'
  need "key login as admin@localhost works" sudo -u admin ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=5 -i /home/admin/.ssh/id_ed25519 admin@127.0.0.1 true
}
solve() { sed -i 's/no/yes/' /etc/ssh/sshd_config.d/10-hardening.conf; chmod 755 /home/admin; chmod 700 /home/admin/.ssh; chmod 600 /home/admin/.ssh/authorized_keys; systemctl reload ssh; }
