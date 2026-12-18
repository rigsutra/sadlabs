ID=an04; TOPIC=configuration-management; LEVEL=medium; TYPE=fix; TIME=30
TITLE="Templates and handlers: render the vhost, reload only on change"
DESC="/home/admin/ansible deploys a small nginx site to host web1 (group 'web').
Its settings live in group_vars/web.yml (site_port, site_name, site_root).
Right now site.yml copies a static vhost file with the wrong port and
RESTARTS nginx on every run.

Task: rewrite the vhost as a Jinja2 template (templates/ directory) using the
group variables, deploy it to /etc/nginx/conf.d/demo.conf, and make nginx
RELOAD (not restart) through a handler that only fires when the config file
actually changed. The site must serve 'hello from <site_name>' for
http://localhost:<site_port>/ with the right Host header. Runs as admin with
become.

Check: sadcheck (runs the playbook repeatedly, also with a different
site_port passed via -e, and watches the nginx master process)"
HINTS=("Variables from group_vars are available inside templates as {{ site_port }}. ansible.builtin.template renders templates/*.j2 on the target; 'notify:' names a handler, which runs once at the end of the play, only if the task reported changed."
       "ansible-playbook site.yml --diff --check shows what would change. 'state: reloaded' keeps the nginx master process; 'restarted' replaces it.")
SOLUTION="templates/demo.conf.j2: server { listen {{ site_port }}; server_name {{ site_name }}; root {{ site_root }}; ... }.
Tasks: file (site_root directory), copy content to index.html, template -> /etc/nginx/conf.d/demo.conf with notify: reload nginx.
handlers: - name: reload nginx / ansible.builtin.service: name=nginx state=reloaded. Remove the unconditional restart task."
setup() {
  local d=/home/admin/ansible
  rm -rf $d /etc/nginx/conf.d/demo.conf /var/www/demo; mkdir -p $d/group_vars $d/templates $d/files
  printf '[defaults]\ninventory = ./inventory\ninterpreter_python = auto_silent\nretry_files_enabled = False\n' > $d/ansible.cfg
  printf '[web]\nweb1 ansible_connection=local\n' > $d/inventory
  cat > $d/group_vars/web.yml <<'Y'
site_port: 8088
site_name: demo.example
site_root: /var/www/demo
Y
  cat > $d/files/demo.conf <<'N'
server {
    listen 80;
    server_name localhost;
    root /usr/share/nginx/html;
}
N
  cat > $d/site.yml <<'Y'
---
- hosts: web
  become: true
  tasks:
    - name: web root
      ansible.builtin.file:
        path: "{{ site_root }}"
        state: directory
        mode: "0755"

    - name: index page
      ansible.builtin.copy:
        content: "hello from {{ site_name }}\n"
        dest: "{{ site_root }}/index.html"
        mode: "0644"

    - name: vhost
      ansible.builtin.copy:
        src: demo.conf
        dest: /etc/nginx/conf.d/demo.conf

    - name: restart nginx
      ansible.builtin.service:
        name: nginx
        state: restarted
Y
  systemctl enable --now nginx >/dev/null 2>&1
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible
  local run="cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml"
  runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 60 ansible-playbook --syntax-check site.yml" >/dev/null 2>&1 || { bad "syntax check fails"; return; }
  grep -rq 'template' $d/site.yml && ls $d/templates/*.j2 >/dev/null 2>&1 && ok "uses the template module with a .j2 file" || bad "site.yml must deploy a templates/*.j2 file with the template module"
  grep -q 'handlers:' $d/site.yml && ok "has a handlers section" || bad "no handler defined in site.yml"
  ! grep -qE 'state:\s*restarted' $d/site.yml && ok "no unconditional restart" || bad "nginx is still restarted"
  systemctl is-active nginx >/dev/null 2>&1 || systemctl start nginx
  local out; out=$(runuser -l admin -c "$run" 2>&1)
  echo "$out" | grep -q 'failed=0' && echo "$out" | grep -q 'unreachable=0' && ok "playbook runs cleanly" || { bad "playbook run fails"; return; }
  need "config renders listen/server_name/root from vars" bash -c 'f=/etc/nginx/conf.d/demo.conf; grep -Eq "listen\s+8088\s*;" $f && grep -Eq "server_name\s+demo.example\s*;" $f && grep -Eq "root\s+/var/www/demo\s*;" $f'
  need "nginx -t passes" nginx -t
  need "served content matches site_name" bash -c '[ "$(curl -s -H "Host: demo.example" http://127.0.0.1:8088/)" = "hello from demo.example" ]'
  local pid1 pid2 o2 ch
  pid1=$(systemctl show -p MainPID --value nginx)
  o2=$(runuser -l admin -c "$run" 2>&1)
  ch=$(echo "$o2" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^changed=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  pid2=$(systemctl show -p MainPID --value nginx)
  [ "$ch" = 0 ] && ! echo "$o2" | grep -q 'RUNNING HANDLER' && [ "$pid1" = "$pid2" ] && ok "no-op run: changed=0, no handler, nginx untouched" || bad "a no-op run still changes things or triggers a handler (changed=$ch)"
  local o3; o3=$(runuser -l admin -c "$run -e site_port=8089" 2>&1)
  pid2=$(systemctl show -p MainPID --value nginx)
  echo "$o3" | grep -q 'RUNNING HANDLER' && ok "handler fired when the template changed" || bad "handler did not fire after the config changed"
  [ "$pid1" = "$pid2" ] && ok "nginx was reloaded, not restarted" || bad "nginx master PID changed: restart instead of reload"
  need "new port 8089 is served" bash -c '[ "$(curl -s -H "Host: demo.example" http://127.0.0.1:8089/)" = "hello from demo.example" ]'
  runuser -l admin -c "$run" >/dev/null 2>&1
}
solve() {
  local d=/home/admin/ansible
  cat > $d/templates/demo.conf.j2 <<'N'
# managed by ansible
server {
    listen {{ site_port }};
    server_name {{ site_name }};
    root {{ site_root }};
    index index.html;
}
N
  cat > $d/site.yml <<'Y'
---
- hosts: web
  become: true
  tasks:
    - name: web root
      ansible.builtin.file:
        path: "{{ site_root }}"
        state: directory
        mode: "0755"

    - name: index page
      ansible.builtin.copy:
        content: "hello from {{ site_name }}\n"
        dest: "{{ site_root }}/index.html"
        mode: "0644"

    - name: vhost
      ansible.builtin.template:
        src: demo.conf.j2
        dest: /etc/nginx/conf.d/demo.conf
        mode: "0644"
      notify: reload nginx

  handlers:
    - name: reload nginx
      ansible.builtin.service:
        name: nginx
        state: reloaded
Y
}
