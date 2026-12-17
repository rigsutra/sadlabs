ID=sc03; TOPIC=security; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Security audit: sensitive file permissions"
DESC="A compliance scan flagged this server. Fix the findings:

  1. /etc/shadow must not be readable by others
  2. SSH host PRIVATE keys (/etc/ssh/ssh_host_*_key) must be 600 root:root
  3. No file in /etc may be world-writable
  4. /tmp must keep its sticky bit (mode 1777)

Task: fix all of them without breaking logins or sudo.

Check: sadcheck"
HINTS=("stat -c '%a %U:%G %n' FILE shows mode and owner. find /etc -xdev -type f -perm -o+w lists world-writable files."
       "On Debian, /etc/shadow is normally 640 root:shadow.")
SOLUTION="chmod 640 /etc/shadow; chown root:shadow /etc/shadow
chmod 600 /etc/ssh/ssh_host_*_key; chown root:root /etc/ssh/ssh_host_*_key
find /etc -xdev -type f -perm -o+w -exec chmod o-w {} +
chmod 1777 /tmp"
setup() {
  chmod 644 /etc/shadow; chmod 644 /etc/ssh/ssh_host_*_key
  chmod 666 /etc/crontab /etc/ssh/sshd_config; echo x > /etc/app.ini; chmod 777 /etc/app.ini
  chmod 777 /tmp
}
check() {
  need "/etc/shadow not world-readable" bash -c '[ $(( 0$(stat -c %a /etc/shadow) & 4 )) = 0 ]'
  need "ssh host keys are 600 root:root" bash -c 'for k in /etc/ssh/ssh_host_*_key; do [ "$(stat -c "%a %U:%G" $k)" = "600 root:root" ] || exit 1; done'
  need "no world-writable files in /etc" bash -c '[ -z "$(find /etc -xdev -type f -perm -o+w)" ]'
  need "/tmp is 1777" bash -c '[ "$(stat -c %a /tmp)" = 1777 ]'
  need "sudo still works" sudo -u admin sudo -n true
  need "password auth still works (shadow readable by root)" bash -c "echo 'admin:Test12345!' | chpasswd && printf 'Test12345!\n' | script -qc 'su admin -c \"echo SU_OK\"' /dev/null | grep -q SU_OK"
}
solve() { chmod 640 /etc/shadow; chown root:shadow /etc/shadow; chmod 600 /etc/ssh/ssh_host_*_key; find /etc -xdev -type f -perm -o+w -exec chmod o-w {} +; chmod 1777 /tmp; }
