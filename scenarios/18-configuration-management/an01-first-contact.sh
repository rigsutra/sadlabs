ID=an01; TOPIC=configuration-management; LEVEL=easy; TYPE=fix; TIME=20
TITLE="First contact: ansible can't reach its hosts"
DESC="Your team keeps an Ansible project in /home/admin/ansible. Two managed
hosts, web1 and web2, are described in its inventory (both are simply this
machine, reached with a local connection). Nothing works yet.

Task: from /home/admin/ansible, as the admin user, make
  ansible all -m ping
succeed for BOTH hosts, using only the project's own configuration (no -i).
Then write the value of the variable app_port that web2 ends up with (after
all variable sources are merged) into /home/admin/mysolution.

Check: sadcheck (runs ansible as admin from the project directory)"
HINTS=("ansible --version shows which config file is in use and ansible-inventory --list parses the inventory. Read the error text: it names the file and line."
       "Three separate problems: where ansible.cfg points, the YAML indentation, and the connection plugin name. ansible-inventory --host web2 prints every variable a host gets; the winning app_port is there.")
SOLUTION="1) ansible.cfg: inventory = ./inventory/hosts.yml (the file is in the inventory directory, not inventory.ini).
2) Fix the indentation in inventory/hosts.yml (keys of one host must line up) and ansible_connection: locall -> local.
3) ansible all -m ping now returns pong twice. 4) ansible-inventory --host web2 | grep app_port: host_vars/web2.yml beats the inline host var and group_vars. Write that number to ~/mysolution."
setup() {
  local d=/home/admin/ansible
  rm -rf $d; mkdir -p $d/inventory/host_vars $d/inventory/group_vars
  cat > $d/ansible.cfg <<'C'
[defaults]
inventory = ./inventory.ini
interpreter_python = auto_silent
host_key_checking = False
C
  cat > $d/inventory/hosts.yml <<'Y'
all:
  children:
    webservers:
      hosts:
        web1:
          ansible_connection: local
        web2:
          ansible_connection: locall
          app_port: 9090
      ansible_connection: local
Y
  echo 'app_port: 8080' > $d/inventory/group_vars/webservers.yml
  local p=$((8100 + RANDOM % 800))
  echo "app_port: $p" > $d/inventory/host_vars/web2.yml
  expect "$p"
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible out
  out=$(runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 60 ansible all -m ping -o" 2>&1)
  echo "$out" | grep -q 'web1 | SUCCESS' && ok "web1 answers ping" || bad "web1 does not answer ping"
  echo "$out" | grep -q 'web2 | SUCCESS' && ok "web2 answers ping" || bad "web2 does not answer ping"
  need "host_vars/web2.yml still in place" grep -q app_port $d/inventory/host_vars/web2.yml
  check_answer
}
solve() {
  local d=/home/admin/ansible
  sed -i 's|inventory.ini|inventory/hosts.yml|' $d/ansible.cfg
  cat > $d/inventory/hosts.yml <<'Y'
all:
  children:
    webservers:
      hosts:
        web1:
          ansible_connection: local
        web2:
          ansible_connection: local
          app_port: 9090
Y
  cat "$SAD/expected" > $ANSWER; chown admin:admin $ANSWER
}
