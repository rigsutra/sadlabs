ID=sc02; TOPIC=security; LEVEL=hard; TYPE=fix; TIME=30
TITLE="The miner that always comes back"
DESC="A (fake) crypto miner, 'kdevtmpfsi', runs on this server. Every time it's
killed it comes back: sometimes within a minute, sometimes when someone logs in,
sometimes after a reboot.

Task: kill it and remove EVERY persistence mechanism it installed, so it
won't come back after a reboot or a user login. Remove its files too.

Check: sadcheck"
HINTS=("Check the usual persistence places: crontabs (all users + /etc/cron.*), systemd units (systemctl list-unit-files --state=enabled), shell startup files (/etc/profile.d, ~/.bashrc), authorized_keys."
       "Search for the binary's path everywhere: grep -rl kdevtmpfsi /etc /home /root /var/spool/cron 2>/dev/null")
SOLUTION="It uses 4 persistence mechanisms:
 1. root crontab: */1 * * * * entry          -> crontab -e (remove)
 2. systemd: /etc/systemd/system/dbus-broker-helper.service (enabled) -> systemctl disable --now, rm, daemon-reload
 3. /etc/profile.d/zz-locale.sh relaunches it at login -> rm
 4. an attacker SSH key appended to /root/.ssh/authorized_keys -> remove that line
Then pkill -f kdevtmpfsi and rm -rf /var/tmp/.ICE-unix-x."
setup() {
  mkdir -p /var/tmp/.ICE-unix-x
  printf '#!/bin/bash\nexec -a kdevtmpfsi sleep infinity\n' > /var/tmp/.ICE-unix-x/kdevtmpfsi; chmod 755 /var/tmp/.ICE-unix-x/kdevtmpfsi
  local L='pgrep -x kdevtmpfsi >/dev/null || (setsid /var/tmp/.ICE-unix-x/kdevtmpfsi >/dev/null 2>&1 &)'
  (crontab -l 2>/dev/null; echo "*/1 * * * * $L") | crontab -
  printf '[Unit]\nDescription=D-Bus broker helper\n[Service]\nExecStart=/var/tmp/.ICE-unix-x/kdevtmpfsi\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/dbus-broker-helper.service
  systemctl daemon-reload; systemctl enable dbus-broker-helper 2>/dev/null
  echo "$L" > /etc/profile.d/zz-locale.sh
  mkdir -p /root/.ssh; echo "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl miner@c2" >> /root/.ssh/authorized_keys
  systemctl start dbus-broker-helper
}
check() {
  sudo -u admin bash -lc true >/dev/null 2>&1; sleep 1
  need "miner not running (even after a login)" bash -c '! pgrep -x kdevtmpfsi'
  need "no cron persistence" bash -c '! grep -rqs kdevtmpfsi /var/spool/cron /etc/cron* /etc/crontab'
  need "no systemd persistence" bash -c '! grep -rqs kdevtmpfsi /etc/systemd /lib/systemd/system'
  need "no login-script persistence" bash -c '! grep -rqs kdevtmpfsi /etc/profile /etc/profile.d /etc/bash.bashrc /home/*/.bashrc /home/*/.profile /root/.bashrc /root/.profile'
  need "attacker SSH key removed" bash -c '! grep -qs "miner@c2" /root/.ssh/authorized_keys'
  need "miner files removed" test ! -e /var/tmp/.ICE-unix-x/kdevtmpfsi
}
solve() {
  crontab -l | grep -v kdevtmpfsi | crontab -
  systemctl disable --now dbus-broker-helper 2>/dev/null; rm -f /etc/systemd/system/dbus-broker-helper.service; systemctl daemon-reload
  rm -f /etc/profile.d/zz-locale.sh; sed -i '/miner@c2/d' /root/.ssh/authorized_keys
  pkill -x kdevtmpfsi; rm -rf /var/tmp/.ICE-unix-x
}
