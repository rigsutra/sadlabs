ID=an06; TOPIC=configuration-management; LEVEL=medium; TYPE=fix; TIME=30
TITLE="A database password sits in plain text in git-bound vars"
DESC="/home/admin/ansible deploys /etc/app/db.conf containing the database
password, which is read from group_vars. The password is stored in plain text,
and copies of it may be scattered around the project.

Task:
  - create the vault password file /home/admin/.vault_pass (owner admin,
    mode 600, one line of your choosing)
  - encrypt the secret with ansible-vault so no plaintext of the database
    password remains ANYWHERE under /home/admin/ansible (hidden files, backups,
    comments and notes included)
  - the playbook must still deploy it: /etc/app/db.conf (owner root, mode 600)
    containing the line password=<the same password>
  - make plain 'ansible-playbook site.yml' work without prompting (configure
    the vault password file in ansible.cfg)
Runs as admin with become.

Check: sadcheck (greps the project for the password, then runs the playbook)"
HINTS=("grep -rn PASSWORD-OR-PART /home/admin/ansible finds copies. ansible-vault encrypt FILE --vault-password-file ~/.vault_pass encrypts a whole vars file; 'ansible-vault view' lets you confirm."
       "ansible.cfg [defaults] vault_password_file = /home/admin/.vault_pass lets every command decrypt automatically. Keep the key file outside the project directory, with chmod 600.")
SOLUTION="echo some-key > ~/.vault_pass; chmod 600 ~/.vault_pass. Delete the stray copies (backup file, notes, comment in site.yml).
ansible-vault encrypt group_vars/all/vars.yml; add 'vault_password_file = /home/admin/.vault_pass' to ansible.cfg. Run ansible-playbook site.yml and confirm db.conf."
setup() {
  local d=/home/admin/ansible pw="Tr0ub-$RANDOM$RANDOM"
  rm -rf $d /etc/app /home/admin/.vault_pass; mkdir -p $d/group_vars/all
  printf '%s\n' "$pw" > "$SAD/dbpass"; chmod 600 "$SAD/dbpass"
  printf '[defaults]\ninventory = ./inventory\ninterpreter_python = auto_silent\nretry_files_enabled = False\n' > $d/ansible.cfg
  printf '[all]\nlocalhost ansible_connection=local\n' > $d/inventory
  printf 'db_user: appuser\ndb_password: %s\n' "$pw" > $d/group_vars/all/vars.yml
  cp $d/group_vars/all/vars.yml $d/group_vars/all/vars.yml.bak
  printf 'Handover notes: the db password is %s, do not lose it.\n' "$pw" > $d/NOTES.txt
  cat > $d/site.yml <<Y
---
# old password was $pw -- remove after rotation
- hosts: all
  become: true
  tasks:
    - name: app config dir
      ansible.builtin.file:
        path: /etc/app
        state: directory
        mode: "0755"

    - name: database settings
      ansible.builtin.copy:
        content: |
          user={{ db_user }}
          password={{ db_password }}
        dest: /etc/app/db.conf
        owner: root
        mode: "0600"
Y
  chown -R admin:admin $d
}
check() {
  local d=/home/admin/ansible pw; pw=$(cat "$SAD/dbpass")
  local vp=/home/admin/.vault_pass
  [ -s $vp ] && [ "$(stat -c '%U %a' $vp)" = "admin 600" ] && ok "vault password file exists, admin, mode 600" || bad "$vp must exist, be non-empty, owned by admin with mode 600"
  if grep -rqF -- "$pw" $d 2>/dev/null; then bad "plaintext password still present: $(grep -rlF -- "$pw" $d | tr '\n' ' ')"; else ok "no plaintext password under $d"; fi
  grep -rlq '^\$ANSIBLE_VAULT;' $d && ok "an ansible-vault encrypted file exists" || bad "nothing under the project is vault-encrypted"
  [ -s $vp ] || return
  rm -rf /etc/app
  local o; o=$(runuser -l admin -c "cd $d && ANSIBLE_NOCOLOR=1 timeout 120 ansible-playbook site.yml" 2>&1)
  echo "$o" | grep -q 'failed=0' && echo "$o" | grep -q 'unreachable=0' && ok "playbook runs without a password prompt" || { bad "playbook fails (vault configured in ansible.cfg?)"; return; }
  need "db.conf contains the real password, root, mode 600" bash -c "grep -qxF 'password=$pw' /etc/app/db.conf && [ \"\$(stat -c '%U %a' /etc/app/db.conf)\" = 'root 600' ]"
}
solve() {
  local d=/home/admin/ansible pw; pw=$(cat "$SAD/dbpass")
  echo "lab-vault-key" > /home/admin/.vault_pass; chmod 600 /home/admin/.vault_pass; chown admin:admin /home/admin/.vault_pass
  rm -f $d/group_vars/all/vars.yml.bak $d/NOTES.txt
  sed -i '/old password was/d' $d/site.yml
  sed -i 's|^\[defaults\]|[defaults]\nvault_password_file = /home/admin/.vault_pass|' $d/ansible.cfg
  runuser -l admin -c "cd $d && ansible-vault encrypt group_vars/all/vars.yml " >/dev/null
}
