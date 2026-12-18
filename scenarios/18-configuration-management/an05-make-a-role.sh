ID=an05; TOPIC=configuration-management; LEVEL=medium; TYPE=fix; TIME=30
TITLE="Turn the flat playbook into a role"
DESC="/home/admin/ansible/site.yml is one long flat playbook that sets up a tiny
'greeter' config: user greeter, /etc/greeter, and /etc/greeter/greeter.conf
rendered from a template with 'message=' and 'port=' lines, plus a handler.
Variables are hard-wired in the play's vars: section.

Task: refactor it into a role named 'greeter':
  roles/greeter/tasks/main.yml, handlers/main.yml, templates/greeter.conf.j2,
  defaults/main.yml (defining greeter_message and greeter_port with the
  current values)
and make site.yml do nothing but apply that role to all hosts (no tasks: or
handlers: left in site.yml). Behaviour must stay the same: it converges, a
second run changes nothing, and values set in the inventory (host or group
vars) override the role defaults. Runs as admin with become.

Check: sadcheck (resets greeter, runs the play, runs again, then re-runs with
values supplied by a different inventory)"
HINTS=("A role is only a directory convention: ansible looks for tasks/main.yml, handlers/main.yml, defaults/main.yml and templates/ inside roles/<name>/. 'ansible-playbook site.yml --list-tasks' shows role-prefixed task names when it works."
       "Put overridable values in defaults/ (lowest precedence), not vars/. Tasks in a role find templates in the role's own templates/ directory by file name.")
SOLUTION="mkdir -p roles/greeter/{tasks,handlers,templates,defaults}; move the tasks list (without the tasks: key) to tasks/main.yml, handlers to handlers/main.yml, the j2 to roles/greeter/templates/, and vars into defaults/main.yml.
site.yml: - hosts: all / become: true / roles: [greeter]."
setup() {
  local d=/home/admin/ansible
  rm -rf $d /etc/greeter; userdel greeter >/dev/null 2>&1; mkdir -p $d/templates
  printf '[defaults]\ninventory = ./inventory\ninterpreter_python = auto_silent\nretry_files_enabled = False\n' > $d/ansible.cfg
  printf '[all]\nlocalhost ansible_connection=local\n' > $d/inventory
  cat > $d/templates/greeter.conf.j2 <<'T'
# managed by ansible
message={{ greeter_message }}
port={{ greeter_port }}
T
  cat > $d/site.yml <<'Y'
---
- hosts: all
  become: true
  vars:
    greeter_message: Hello from the lab
    greeter_port: 7070
  tasks:
    - name: greeter user
      ansible.builtin.user:
        name: greeter
        system: true
        shell: /usr/sbin/nologin

    - name: greeter config dir
      ansible.builtin.file:
        path: /etc/greeter
        state: directory
        mode: "0755"

    - name: greeter config
      ansible.builtin.template:
        src: greeter.conf.j2
        dest: /etc/greeter/greeter.conf
        owner: greeter
        mode: "0640"
      notify: announce change

  handlers:
    - name: announce change
      ansible.builtin.debug:
        msg: greeter config changed
Y
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible R=/home/admin/ansible/roles/greeter
  local run="cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml"
  local rc=0 f
  for f in tasks/main.yml handlers/main.yml defaults/main.yml; do [ -s $R/$f ] || rc=1; done
  ls $R/templates/greeter.conf.j2 >/dev/null 2>&1 || rc=1
  [ $rc = 0 ] && ok "role directory layout present" || { bad "roles/greeter needs tasks, handlers, defaults (each with main.yml) and templates/greeter.conf.j2"; return; }
  ! grep -qE '^\s*(tasks|handlers|vars):' $d/site.yml && grep -q greeter $d/site.yml && ok "site.yml only applies the role" || bad "site.yml must only apply the greeter role (no tasks:/handlers:/vars:)"
  grep -q '^greeter_message:' $R/defaults/main.yml && grep -q '^greeter_port:' $R/defaults/main.yml && ok "defaults define the variables" || bad "defaults/main.yml must define greeter_message and greeter_port"
  local lt; lt=$(runuser -l admin -c "$run --list-tasks" 2>&1 | grep -c 'greeter : ')
  [ "$lt" -ge 3 ] && ok "tasks come from the role ($lt)" || bad "ansible does not run at least 3 tasks from role greeter"
  userdel greeter >/dev/null 2>&1; rm -rf /etc/greeter
  local o1 o2 c2
  o1=$(runuser -l admin -c "$run" 2>&1)
  echo "$o1" | grep -q 'failed=0' && echo "$o1" | grep -q 'unreachable=0' && ok "playbook converges" || { bad "playbook run fails"; return; }
  need "greeter.conf has default message and port" bash -c 'grep -qx "message=Hello from the lab" /etc/greeter/greeter.conf && grep -qx port=7070 /etc/greeter/greeter.conf && [ "$(stat -c "%U %a" /etc/greeter/greeter.conf)" = "greeter 640" ]'
  echo "$o1" | grep -q 'RUNNING HANDLER \[greeter : ' && ok "role handler fired" || bad "the handler did not run from inside the role"
  o2=$(runuser -l admin -c "$run" 2>&1)
  c2=$(echo "$o2" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^changed=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  [ "$c2" = 0 ] && echo "$o2" | grep -q 'ok=' && ok "second run changes nothing" || bad "second run reports changed=$c2"
  printf '[all]\nlocalhost ansible_connection=local greeter_message=FROMINV greeter_port=7171\n' > /tmp/inv-an05; chmod 644 /tmp/inv-an05
  runuser -l admin -c "$run -i /tmp/inv-an05" >/dev/null 2>&1
  need "inventory values override role defaults" bash -c 'grep -qx message=FROMINV /etc/greeter/greeter.conf && grep -qx port=7171 /etc/greeter/greeter.conf'
  rm -f /tmp/inv-an05
  runuser -l admin -c "$run" >/dev/null 2>&1
}
solve() {
  local d=/home/admin/ansible R=/home/admin/ansible/roles/greeter
  mkdir -p $R/tasks $R/handlers $R/templates $R/defaults
  mv $d/templates/greeter.conf.j2 $R/templates/
  printf 'greeter_message: Hello from the lab\ngreeter_port: 7070\n' > $R/defaults/main.yml
  cat > $R/tasks/main.yml <<'Y'
---
- name: greeter user
  ansible.builtin.user:
    name: greeter
    system: true
    shell: /usr/sbin/nologin

- name: greeter config dir
  ansible.builtin.file:
    path: /etc/greeter
    state: directory
    mode: "0755"

- name: greeter config
  ansible.builtin.template:
    src: greeter.conf.j2
    dest: /etc/greeter/greeter.conf
    owner: greeter
    mode: "0640"
  notify: announce change
Y
  cat > $R/handlers/main.yml <<'Y'
---
- name: announce change
  ansible.builtin.debug:
    msg: greeter config changed
Y
  printf -- '---\n- hosts: all\n  become: true\n  roles:\n    - greeter\n' > $d/site.yml
  chown -R admin:admin $d
}
