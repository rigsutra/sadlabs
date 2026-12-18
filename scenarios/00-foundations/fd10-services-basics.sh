ID=fd10; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=10
TITLE="Services basics: bring nginx up and keep it up"
DESC="nginx (a web server) is installed but it is stopped and will not start at boot.

Task:
  1. Start nginx now.
  2. Make it start automatically at boot.
  3. Write the PID of nginx's MASTER process to /home/admin/mysolution.

Check: sadcheck

Commands that help:
  sudo systemctl status nginx      show state and the main PID
  sudo systemctl start nginx       start now
  sudo systemctl enable nginx      start at boot (does not start it now)
  systemctl is-active nginx        prints active / inactive
  systemctl show -p MainPID nginx  print the main PID"
HINTS=("'systemctl enable --now nginx' does both start and enable. The 'Main PID' line of status is the master.")
SOLUTION="'start' affects now, 'enable' affects boot; they are independent ('enable --now' does both).
sudo systemctl enable --now nginx
systemctl show -p MainPID --value nginx > ~/mysolution
nginx runs one master process and several workers; the master is the one systemd tracks."
setup() { systemctl disable --now nginx >/dev/null 2>&1; true; }
check() {
  need "nginx is active" systemctl is-active nginx
  need "nginx is enabled at boot" systemctl is-enabled nginx
  need "answer is nginx's master PID" bash -c '[ "$(tr -d "[:space:]" < /home/admin/mysolution)" = "$(systemctl show -p MainPID --value nginx)" ] && [ "$(systemctl show -p MainPID --value nginx)" != 0 ]'
}
solve() { systemctl enable --now nginx; sleep 1; systemctl show -p MainPID --value nginx > mysolution; }
