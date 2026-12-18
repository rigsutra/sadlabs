ID=cp07; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=120
TITLE="Capstone: automate the fleet with Ansible"
DESC="The team is done hand-building servers. Write the Ansible code that builds the whole 'fleet'
(two app servers behind an nginx load balancer) and keeps it that way.
To keep it offline, every inventory host is THIS machine (ansible_connection=local); each app
host gets its own port, config file and systemd unit, so they don't collide.

Work in /home/admin/fleet as admin (sudo works without a password, use become).
Given: files/appserver.py (the app) and SECRETS.txt (the API key, in plain text, for now).

1. Inventory and config
   - /home/admin/fleet/ansible.cfg uses /home/admin/fleet/inventory.ini
   - group 'app': app1 (app_port 9201) and app2 (app_port 9202); group 'lb': lb1
   - ansible all -m ping succeeds
2. Roles, run by site.yml (app role on 'app', lb role on 'lb')
   - roles/app: /opt/fleet/appserver.py; /etc/fleet/<host>.conf from a template with lines
       name=<inventory hostname>  port=<app_port>  api_key=<the key>  (mode 0600)
     and a systemd unit fleet-<host>.service running: python3 /opt/fleet/appserver.py /etc/fleet/<host>.conf
     enabled and started; restarted by a handler only when its config changes
   - roles/lb: nginx serving port 8085 that round-robins over EVERY host in group 'app'
     (built from the inventory, not hard-coded); nginx enabled and running; reload via a handler
3. Secrets: api_key lives in ansible-vault encrypted vars; the vault password is in
   /home/admin/.fleet_vault (mode 600) and ansible.cfg points to it. Delete SECRETS.txt:
   no plaintext key may remain under /home/admin/fleet.
4. Desired state: a second run of site.yml changes nothing (changed=0), and a run repairs drift.
   Adding a host to group 'app' must be enough to scale out (the checker adds app3 on 9203).

Check: sadcheck (runs ansible-playbook site.yml as admin several times; takes a few minutes)"
HINTS=("Skeleton: ansible.cfg ([defaults] inventory=..., vault_password_file=...), inventory.ini, site.yml, roles/app/{tasks,handlers,templates}/, roles/lb/{tasks,handlers,templates}/, group_vars/app/vault.yml."
       "Every host is local, so tasks for app1 and app2 run on the same machine: name everything after inventory_hostname (fleet-{{ inventory_hostname }}, /etc/fleet/{{ inventory_hostname }}.conf)."
       "The lb template can read other hosts' variables: {% for h in groups['app'] %} server 127.0.0.1:{{ hostvars[h].app_port }};{% endfor %}"
       "Use modules, not shell: copy, template (notify: restart), systemd (daemon_reload, enabled, state), file. Handlers keep runs idempotent."
       "ansible-vault create group_vars/app/vault.yml --vault-password-file ~/.fleet_vault (or encrypt the file you write). Then rm SECRETS.txt.")
SOLUTION="ansible.cfg: [defaults] inventory=/home/admin/fleet/inventory.ini, vault_password_file=/home/admin/.fleet_vault.
inventory.ini: [app] app1 app_port=9201 / app2 app_port=9202, [lb] lb1, [all:vars] ansible_connection=local.
group_vars/app/vault.yml (encrypted): api_key: <key>.
roles/app/tasks: copy appserver.py; template fleet.conf.j2 -> /etc/fleet/{{ inventory_hostname }}.conf mode 0600 notify restart;
template unit -> /etc/systemd/system/fleet-{{ inventory_hostname }}.service notify restart; systemd enabled/started daemon_reload.
roles/app/handlers: systemd name=fleet-{{ inventory_hostname }} state=restarted daemon_reload=yes.
roles/lb: template an nginx site with upstream { {% for h in groups['app'] %}server 127.0.0.1:{{ hostvars[h].app_port }};{% endfor %} }
on listen 8085, notify reload nginx; service nginx enabled/started.
site.yml: - hosts: app, become: yes, roles: [app]  - hosts: lb, become: yes, roles: [lb].
This is configuration management in a nutshell: inventory as data, roles as code, secrets encrypted, runs idempotent."

FD=/home/admin/fleet
play() { # play [extra args] -> runs site.yml as admin, output in $SAD/cp07.out
  runuser -u admin -- bash -c "cd $FD && ANSIBLE_NOCOLOR=1 ANSIBLE_FORCE_COLOR=0 timeout 240 ansible-playbook site.yml $*" > $SAD/cp07.out 2>&1
}
recap_ok() { grep -q 'PLAY RECAP' $SAD/cp07.out && ! grep -E '^\S+\s+:.*(unreachable|failed)=[1-9]' $SAD/cp07.out | grep -q .; }
recap_nochange() { recap_ok && ! grep -E '^\S+\s+:.*changed=[1-9]' $SAD/cp07.out | grep -q .; }
lb_seen() { local i out=""; for i in $(seq 1 60); do out="$out $(curl -s --max-time 3 http://127.0.0.1:8085/)"; done; echo "$out"; }

setup() {
  mkdir -p $FD/files
  cat > $FD/files/appserver.py <<'PY'
#!/usr/bin/python3
"""fleet app server: python3 appserver.py /etc/fleet/<name>.conf"""
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
conf = dict(l.strip().split("=", 1) for l in open(sys.argv[1]) if "=" in l)
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        body = (conf["name"] + " ok\n") if conf.get("api_key") else "no api_key configured\n"
        self.send_response(200 if conf.get("api_key") else 500); self.end_headers(); self.wfile.write(body.encode())
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", int(conf["port"])), H).serve_forever()
PY
  local key; key="fk-$(head -c 10 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  echo "$key" > $SAD/cp07.key; chmod 600 $SAD/cp07.key
  printf '# the fleet API key: move it into ansible-vault, then delete this file\napi_key: %s\n' "$key" > $FD/SECRETS.txt
  chown -R admin:admin $FD
}

check() {
  local key out; key=$(cat $SAD/cp07.key 2>/dev/null)

  milestone "1. Inventory and config"
  need "ansible.cfg uses inventory.ini" bash -c "grep -qE '^\s*inventory\s*=\s*(/home/admin/fleet/|\./)?inventory\.ini\s*$' $FD/ansible.cfg"
  need "group app = app1, app2; group lb = lb1" bash -c "cd $FD && runuser -u admin -- ansible-inventory --graph 2>/dev/null | tr -d ' |-' | awk '/^@app:/{g=\"app\";next} /^@lb:/{g=\"lb\";next} /^@/{g=\"\";next} g{print g\":\"\$0}' | sort | tr '\n' ' ' | grep -qx 'app:app1 app:app2 lb:lb1 '"
  need "app_port: app1=9201, app2=9202" bash -c "cd $FD && runuser -u admin -- ansible-inventory --host app1 2>/dev/null | grep -q '\"app_port\": 9201' && runuser -u admin -- ansible-inventory --host app2 2>/dev/null | grep -q '\"app_port\": 9202'"
  need "ansible all -m ping succeeds" bash -c "cd $FD && runuser -u admin -- timeout 120 ansible all -m ping >/dev/null 2>&1"

  milestone "2. Roles"
  need "roles/app and roles/lb with tasks and handlers" bash -c "for r in app lb; do ls $FD/roles/\$r/tasks/main.y*ml && ls $FD/roles/\$r/handlers/main.y*ml || exit 1; done"
  need "site.yml applies role app to 'app' and role lb to 'lb'" bash -c "grep -qE 'hosts:\s*app\b' $FD/site.yml && grep -qE 'hosts:\s*lb\b' $FD/site.yml && grep -qE '\b(role:\s*)?app\b' $FD/site.yml"
  play
  need "site.yml runs without failures" recap_ok
  local h p
  for h in app1:9201 app2:9202; do
    p=${h#*:}; h=${h%:*}
    need "fleet-$h enabled and active" bash -c "systemctl is-enabled fleet-$h && systemctl is-active fleet-$h"
    need "$h answers on $p" bash -c "curl -s --max-time 3 http://127.0.0.1:$p/ | grep -qx '$h ok'"
    need "/etc/fleet/$h.conf mode 600 with the key" bash -c "[ \"\$(stat -c %a /etc/fleet/$h.conf)\" = 600 ] && grep -qx 'api_key=$key' /etc/fleet/$h.conf"
  done
  need "nginx enabled and running" bash -c "systemctl is-enabled nginx && systemctl is-active nginx"
  out=$(lb_seen)
  need "port 8085 round-robins over app1 and app2" bash -c "grep -q 'app1 ok' <<< '$out' && grep -q 'app2 ok' <<< '$out'"

  milestone "3. Secrets"
  need "vault password file /home/admin/.fleet_vault is mode 600" bash -c "[ \"\$(stat -c %a /home/admin/.fleet_vault)\" = 600 ]"
  need "ansible.cfg points to the vault password file" bash -c "grep -qE '^\s*vault_password_file\s*=\s*(/home/admin|~)/\.fleet_vault\s*$' $FD/ansible.cfg"
  need "an ansible-vault encrypted file exists" bash -c "grep -rlq '^\\\$ANSIBLE_VAULT' $FD --include='*.yml' --include='*.yaml' || grep -rq '!vault' $FD"
  need "SECRETS.txt is gone" test ! -e $FD/SECRETS.txt
  need "no plaintext key under /home/admin/fleet" bash -c "! grep -rqF '$key' $FD"

  milestone "4. Desired state"
  play
  need "second run: changed=0" recap_nochange
  systemctl stop fleet-app2; rm -f /etc/fleet/app1.conf; systemctl restart fleet-app1 2>/dev/null
  local site; site=$(grep -rlE 'listen\s+8085' /etc/nginx/ 2>/dev/null | head -1)
  [ -n "$site" ] && sed -i --follow-symlinks "s/8085/8086/" "$site" && systemctl reload nginx
  play
  need "drift run succeeds" recap_ok
  out=$(lb_seen)
  need "drift repaired (config, services, nginx)" bash -c "[ -f /etc/fleet/app1.conf ] && systemctl is-active fleet-app2 && grep -q 'app1 ok' <<< '$out' && grep -q 'app2 ok' <<< '$out'"
  printf '[app]\napp3 app_port=9203 ansible_connection=local\n' > /tmp/cp07-extra.ini; chmod 644 /tmp/cp07-extra.ini
  play -i inventory.ini -i /tmp/cp07-extra.ini
  out=$(lb_seen)
  need "scale out: app3 added from inventory alone, behind the LB" bash -c "recap_ok() { grep -q 'PLAY RECAP' $SAD/cp07.out && ! grep -qE 'failed=[1-9]' $SAD/cp07.out; }; recap_ok && systemctl is-active fleet-app3 && grep -q 'app3 ok' <<< '$out'"
  systemctl disable --now fleet-app3 >/dev/null 2>&1
  rm -f /etc/systemd/system/fleet-app3.service /etc/fleet/app3.conf /tmp/cp07-extra.ini; systemctl daemon-reload
  play
}

solve() {
  mkdir -p $FD/group_vars/app $FD/roles/app/{tasks,handlers,templates} $FD/roles/lb/{tasks,handlers,templates}
  head -c 24 /dev/urandom | base64 > /home/admin/.fleet_vault; chmod 600 /home/admin/.fleet_vault; chown admin:admin /home/admin/.fleet_vault
  printf '[defaults]\ninventory = /home/admin/fleet/inventory.ini\nvault_password_file = /home/admin/.fleet_vault\ninterpreter_python = /usr/bin/python3\n' > $FD/ansible.cfg
  printf '[app]\napp1 app_port=9201\napp2 app_port=9202\n\n[lb]\nlb1\n\n[all:vars]\nansible_connection=local\n' > $FD/inventory.ini
  grep '^api_key:' $FD/SECRETS.txt > $FD/group_vars/app/vault.yml
  cat > $FD/site.yml <<'Y'
- hosts: app
  become: true
  roles: [app]
- hosts: lb
  become: true
  roles: [lb]
Y
  cat > $FD/roles/app/tasks/main.yml <<'Y'
- name: dirs
  file: {path: "{{ item }}", state: directory, mode: '0755'}
  loop: [/opt/fleet, /etc/fleet]
- name: app code
  copy: {src: /home/admin/fleet/files/appserver.py, dest: /opt/fleet/appserver.py, mode: '0755'}
  notify: restart app
- name: config
  template: {src: fleet.conf.j2, dest: "/etc/fleet/{{ inventory_hostname }}.conf", mode: '0600'}
  notify: restart app
- name: unit
  template: {src: fleet.service.j2, dest: "/etc/systemd/system/fleet-{{ inventory_hostname }}.service"}
  notify: restart app
- name: running
  systemd: {name: "fleet-{{ inventory_hostname }}", enabled: true, state: started, daemon_reload: true}
Y
  cat > $FD/roles/app/handlers/main.yml <<'Y'
- name: restart app
  systemd: {name: "fleet-{{ inventory_hostname }}", state: restarted, daemon_reload: true}
Y
  printf 'name={{ inventory_hostname }}\nport={{ app_port }}\napi_key={{ api_key }}\n' > $FD/roles/app/templates/fleet.conf.j2
  printf '[Unit]\nDescription=fleet app {{ inventory_hostname }}\n[Service]\nExecStart=/usr/bin/python3 /opt/fleet/appserver.py /etc/fleet/{{ inventory_hostname }}.conf\nRestart=on-failure\n[Install]\nWantedBy=multi-user.target\n' > $FD/roles/app/templates/fleet.service.j2
  cat > $FD/roles/lb/tasks/main.yml <<'Y'
- name: lb site
  template: {src: fleet-lb.conf.j2, dest: /etc/nginx/sites-enabled/fleet-lb.conf}
  notify: reload nginx
- name: nginx running
  service: {name: nginx, enabled: true, state: started}
Y
  cat > $FD/roles/lb/handlers/main.yml <<'Y'
- name: reload nginx
  service: {name: nginx, state: reloaded}
Y
  cat > $FD/roles/lb/templates/fleet-lb.conf.j2 <<'Y'
upstream fleet {
{% for h in groups['app'] %}
    server 127.0.0.1:{{ hostvars[h].app_port }};
{% endfor %}
}
server {
    listen 8085;
    location / { proxy_pass http://fleet; }
}
Y
  rm -f $FD/SECRETS.txt
  chown -R admin:admin $FD
  runuser -u admin -- bash -c "cd $FD && ansible-vault encrypt group_vars/app/vault.yml >/dev/null 2>&1 && ansible-playbook site.yml >/dev/null 2>&1"
}
