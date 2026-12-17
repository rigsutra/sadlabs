ID=up03; TOPIC=users-permissions; LEVEL=medium; TYPE=fix; TIME=15
TITLE="Least-privilege sudo for the deploy user"
DESC="The CI pipeline logs in as 'deploy' and runs:  sudo systemctl restart nginx
It keeps failing with 'deploy is not in the sudoers file' or a password prompt,
although someone 'already added a rule'.

Task: let 'deploy' run exactly 'systemctl restart nginx' as root WITHOUT a
password, and nothing else as root. Keep the sudoers configuration valid.

Check: sadcheck"
HINTS=("Look in /etc/sudoers.d/. Read the comment at the bottom of /etc/sudoers about #includedir."
       "Files in sudoers.d whose name contains a '.' or ends with '~' are silently ignored. Always edit with 'visudo -f' and verify with 'visudo -c'.")
SOLUTION="The rule is in /etc/sudoers.d/deploy.conf, which is ignored because of the dot. It also grants
the wrong command (service) and requires a password. Fix:
  visudo -f /etc/sudoers.d/deploy  ->  deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart nginx
  rm /etc/sudoers.d/deploy.conf; chmod 440 /etc/sudoers.d/deploy; visudo -c
Test it: sudo -l -U deploy"
setup() {
  useradd -m -s /bin/bash deploy; echo 'deploy:Deploy123!' | chpasswd
  echo 'deploy ALL=(ALL) /usr/sbin/service nginx restart' > /etc/sudoers.d/deploy.conf; chmod 440 /etc/sudoers.d/deploy.conf
}
check() {
  need "deploy can 'sudo -n systemctl restart nginx'" sudo -u deploy sudo -n systemctl restart nginx
  need "deploy cannot read /etc/shadow via sudo" bash -c '! sudo -u deploy sudo -n cat /etc/shadow'
  need "deploy cannot get a root shell" bash -c '! sudo -u deploy sudo -n -i true'
  need "sudoers is valid (visudo -c)" visudo -c
}
solve() { rm -f /etc/sudoers.d/deploy.conf; echo 'deploy ALL=(root) NOPASSWD: /usr/bin/systemctl restart nginx' > /etc/sudoers.d/deploy; chmod 440 /etc/sudoers.d/deploy; }
