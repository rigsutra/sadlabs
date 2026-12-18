ID=an02; TOPIC=configuration-management; LEVEL=medium; TYPE=fix; TIME=25
TITLE="site.yml refuses to run"
DESC="/home/admin/ansible/site.yml is meant to configure host app1 (inventory is
fine) so that it ends up with:
  - user 'deploy' with shell /bin/bash
  - directory /opt/webapp owned deploy:deploy, mode 0750
  - /opt/webapp/app.conf, written by the copy module, owner deploy, mode 0640,
    containing the lines mode=production and port=8080
  - webapp.service (already installed) enabled at boot and running
The playbook is broken: it does not even parse, and once it does it has wrong
module arguments and other mistakes.

Task: fix site.yml (keep it using proper modules, no shell/command). It runs as
admin with become (sudo). The checker wipes the user, directory and service
state, then runs 'ansible-playbook site.yml' itself and verifies the result.

Check: sadcheck"
HINTS=("ansible-playbook --syntax-check site.yml first; then run it. Read every 'WARNING' and 'unsupported parameter' message, and check that tasks actually say 'ok' or 'changed' rather than the play matching no hosts."
       "ansible-doc ansible.builtin.file / copy / systemd lists valid parameters and values; copy takes either src or content, not both.")
SOLUTION="Fixes: indent the 'App directory' task like the others; hosts: appservers (the group in the inventory); file parameter 'mod' -> 'mode'; copy: remove src (keep content) and add mode: '0640'; systemd state: running -> started; add group: deploy for the directory."
setup() {
  local d=/home/admin/ansible
  rm -rf $d /opt/webapp; mkdir -p $d
  printf '[defaults]\ninventory = ./inventory\ninterpreter_python = auto_silent\nretry_files_enabled = False\n' > $d/ansible.cfg
  printf '[appservers]\napp1 ansible_connection=local\n' > $d/inventory
  cat > $d/site.yml <<'Y'
---
- name: Configure webapp
  hosts: appserver
  become: true
  tasks:
    - name: Deploy user
      ansible.builtin.user:
        name: deploy
        shell: /bin/bash
        state: present

    - name: App directory
       ansible.builtin.file:
        path: /opt/webapp
        state: directory
        owner: deploy
        mod: "0750"

    - name: App config
      ansible.builtin.copy:
        src: app.conf
        content: "mode=production\nport=8080\n"
        dest: /opt/webapp/app.conf
        owner: deploy

    - name: Service up
      ansible.builtin.systemd:
        name: webapp
        enabled: yes
        state: running
Y
  cat > /etc/systemd/system/webapp.service <<'U'
[Unit]
Description=Webapp placeholder
ConditionPathExists=/opt/webapp/app.conf

[Service]
User=deploy
WorkingDirectory=/opt/webapp
ExecStart=/bin/sleep infinity

[Install]
WantedBy=multi-user.target
U
  systemctl daemon-reload
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible out
  runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 60 ansible-playbook --syntax-check site.yml" >/dev/null 2>&1 \
    && ok "syntax check passes" || { bad "ansible-playbook --syntax-check fails"; return; }
  python3 -c 'import sys,yaml; sys.exit(any(k.split(".")[-1] in ("shell","command","raw") for p in yaml.safe_load(open(sys.argv[1])) for t in p.get("tasks",[]) for k in t))' $d/site.yml && ok "no shell/command/raw used" || bad "site.yml must use modules, not shell/command"
  systemctl stop webapp >/dev/null 2>&1; systemctl disable webapp >/dev/null 2>&1
  userdel -r deploy >/dev/null 2>&1; rm -rf /opt/webapp
  out=$(runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml" 2>&1)
  local ch fl; ch=$(echo "$out" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^changed=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  fl=$(echo "$out" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^(failed|unreachable)=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  [ "$fl" = 0 ] && [ "$ch" -ge 3 ] && ok "playbook runs on a clean host without failures" || bad "playbook run failed or changed nothing (changed=$ch failed=$fl)"
  need "user deploy with /bin/bash" bash -c '[ "$(getent passwd deploy | cut -d: -f7)" = /bin/bash ]'
  need "/opt/webapp is deploy:deploy 750" bash -c '[ "$(stat -c "%U:%G %a" /opt/webapp)" = "deploy:deploy 750" ]'
  need "app.conf content, owner and mode" bash -c 'grep -qx mode=production /opt/webapp/app.conf && grep -qx port=8080 /opt/webapp/app.conf && [ "$(stat -c "%U %a" /opt/webapp/app.conf)" = "deploy 640" ]'
  need "webapp.service enabled" systemctl is-enabled webapp
  need "webapp.service active" systemctl is-active webapp
}
solve() {
  cat > /home/admin/ansible/site.yml <<'Y'
---
- name: Configure webapp
  hosts: appservers
  become: true
  tasks:
    - name: Deploy user
      ansible.builtin.user:
        name: deploy
        shell: /bin/bash
        state: present

    - name: App directory
      ansible.builtin.file:
        path: /opt/webapp
        state: directory
        owner: deploy
        group: deploy
        mode: "0750"

    - name: App config
      ansible.builtin.copy:
        content: "mode=production\nport=8080\n"
        dest: /opt/webapp/app.conf
        owner: deploy
        mode: "0640"

    - name: Service up
      ansible.builtin.systemd:
        name: webapp
        enabled: yes
        state: started
Y
}
