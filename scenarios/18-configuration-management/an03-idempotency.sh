ID=an03; TOPIC=configuration-management; LEVEL=medium; TYPE=fix; TIME=25
TITLE="This playbook changes something every single run"
DESC="/home/admin/ansible/site.yml maintains /etc/idem/app.conf, but every run
reports changes and appends junk. A good playbook reports changed=0 once the
host is already correct.

Required final state:
  - /etc/idem owned root, mode 0750; /etc/idem/.initialized exists
  - /etc/idem/app.conf, owner root, mode 0640, containing each of these lines
    exactly once and no other values for these keys:
        max_conn=50
        log_level=warn
        retries=3
    (other existing lines in the file must be kept)

Task: rewrite site.yml so it reaches that state and a SECOND run reports
changed=0. Use the right modules (file, lineinfile, ...); do not hide changes
with changed_when: false on tasks that really modify things. Runs as admin
with become.

Check: sadcheck (resets /etc/idem, runs the playbook twice, reads PLAY RECAP)"
HINTS=("Run it twice and compare: ansible-playbook site.yml | tail. Tasks marked 'changed' on the second run are the ones to replace. Try --diff and --check too."
       "lineinfile needs regexp to REPLACE a line instead of adding another; file handles directories, owners and modes; command/shell can use 'creates:' or be dropped entirely when a module exists.")
SOLUTION="Replace shell/command with modules: file (path /etc/idem, state directory, mode 0750; and state touch with modification_time: preserve for .initialized or copy force: false),
lineinfile with regexp '^max_conn=' / '^log_level=' / '^retries=' and the new line, and file mode 0640 on app.conf. No '>>' appends."
setup() {
  local d=/home/admin/ansible
  rm -rf $d /etc/idem; mkdir -p $d /etc/idem
  printf '[defaults]\ninventory = ./inventory\ninterpreter_python = auto_silent\nretry_files_enabled = False\n' > $d/ansible.cfg
  printf '[all]\nlocalhost ansible_connection=local\n' > $d/inventory
  printf '# app settings\nmax_conn=10\nlog_level=info\n' > /etc/idem/app.conf
  cp /etc/idem/app.conf "$SAD/idem.orig"
  cat > $d/site.yml <<'Y'
---
- hosts: all
  become: true
  tasks:
    - name: ensure config dir
      ansible.builtin.shell: mkdir -p /etc/idem && chmod 750 /etc/idem

    - name: set max connections
      ansible.builtin.shell: sed -i 's/^max_conn=.*/max_conn=50/' /etc/idem/app.conf

    - name: set log level
      ansible.builtin.lineinfile:
        path: /etc/idem/app.conf
        line: "log_level=warn"

    - name: set retries
      ansible.builtin.shell: echo "retries=3" >> /etc/idem/app.conf

    - name: config permissions
      ansible.builtin.command: chmod 640 /etc/idem/app.conf

    - name: mark initialized
      ansible.builtin.command: touch /etc/idem/.initialized
Y
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible o1 o2
  runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 60 ansible-playbook --syntax-check site.yml" >/dev/null 2>&1 || { bad "syntax check fails"; return; }
  ! grep -qE '>>' $d/site.yml && ok "no shell appends left" || bad "site.yml still appends with >>"
  rm -rf /etc/idem; mkdir -p /etc/idem; cp "$SAD/idem.orig" /etc/idem/app.conf; chmod 644 /etc/idem/app.conf; chmod 755 /etc/idem
  o1=$(runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml" 2>&1)
  o2=$(runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml" 2>&1)
  local f1 c2 f2
  f1=$(echo "$o1" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^(failed|unreachable)=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  f2=$(echo "$o2" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^(failed|unreachable)=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  c2=$(echo "$o2" | awk '/: ok=/{for(i=1;i<=NF;i++) if($i ~ /^changed=/){split($i,a,"=");s+=a[2]}} END{print s+0}')
  [ "$f1" = 0 ] && [ "$f2" = 0 ] && ok "both runs finish without failures" || bad "playbook fails"
  [ "$c2" = 0 ] && echo "$o2" | grep -q 'ok=' && ok "second run reports changed=0" || bad "second run still reports changed=$c2"
  need "app.conf values correct, each once" bash -c 'f=/etc/idem/app.conf; [ "$(grep -cx max_conn=50 $f)" = 1 ] && [ "$(grep -cx log_level=warn $f)" = 1 ] && [ "$(grep -cx retries=3 $f)" = 1 ] && [ "$(grep -c "^max_conn=" $f)" = 1 ] && [ "$(grep -c "^log_level=" $f)" = 1 ] && [ "$(grep -c "^retries=" $f)" = 1 ]'
  need "original comment line kept" grep -qx '# app settings' /etc/idem/app.conf
  need "/etc/idem root 750, app.conf root 640, .initialized exists" bash -c '[ "$(stat -c "%U %a" /etc/idem)" = "root 750" ] && [ "$(stat -c "%U %a" /etc/idem/app.conf)" = "root 640" ] && [ -e /etc/idem/.initialized ]'
}
solve() {
  cat > /home/admin/ansible/site.yml <<'Y'
---
- hosts: all
  become: true
  tasks:
    - name: ensure config dir
      ansible.builtin.file:
        path: /etc/idem
        state: directory
        mode: "0750"

    - name: settings
      ansible.builtin.lineinfile:
        path: /etc/idem/app.conf
        regexp: "^{{ item.key }}="
        line: "{{ item.key }}={{ item.value }}"
        mode: "0640"
      loop:
        - { key: max_conn, value: 50 }
        - { key: log_level, value: warn }
        - { key: retries, value: 3 }

    - name: mark initialized
      ansible.builtin.copy:
        content: ""
        dest: /etc/idem/.initialized
        force: false
        mode: "0644"
Y
}
