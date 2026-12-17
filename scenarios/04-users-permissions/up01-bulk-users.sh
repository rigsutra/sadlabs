ID=up01; TOPIC=users-permissions; LEVEL=easy; TYPE=do; TIME=15
TITLE="Onboarding day: create the new hires"
DESC="HR sent /home/admin/new_hires.csv (username,full_name,group,shell).

Task: for every row, create the user with:
  - a home directory /home/<username>
  - the full name as the GECOS/comment field
  - <group> as a SUPPLEMENTARY group (create the group if missing)
  - the given login shell
Also force each user to change their password at first login (expired password).

Check: sadcheck"
HINTS=("while IFS=, read -r u name grp sh; do ...; done < <(tail -n +2 new_hires.csv)"
       "useradd -m -c \"\$name\" -s \"\$sh\" -G \"\$grp\" \"\$u\"; groupadd -f \"\$grp\"; passwd -e \"\$u\" (or chage -d 0)")
SOLUTION="tail -n +2 new_hires.csv | while IFS=, read -r u name grp sh; do
  groupadd -f \"\$grp\"; useradd -m -c \"\$name\" -s \"\$sh\" -G \"\$grp\" \"\$u\"; chage -d 0 \"\$u\"; done"
setup() {
  cat > /home/admin/new_hires.csv <<'CSV'
username,full_name,group,shell
jdoe,Jane Doe,developers,/bin/bash
rkumar,Ravi Kumar,sre,/bin/bash
mlopez,Maria Lopez,developers,/bin/sh
tchen,Tom Chen,dba,/bin/bash
abose,Anita Bose,sre,/bin/bash
CSV
  chown admin: /home/admin/new_hires.csv
}
check() {
  local u name grp sh
  while IFS=, read -r u name grp sh; do
    need "$u exists with home dir" test -d "/home/$u" -a -n "$(id -u "$u" 2>/dev/null)"
    need "$u comment is '$name'" bash -c "[ \"\$(getent passwd $u | cut -d: -f5 | cut -d, -f1)\" = '$name' ]"
    need "$u in group $grp" bash -c "id -nG $u | tr ' ' '\n' | grep -qx $grp"
    need "$u shell is $sh" bash -c "[ \"\$(getent passwd $u | cut -d: -f7)\" = '$sh' ]"
    need "$u must change password at first login" bash -c "[ \"\$(getent shadow $u | cut -d: -f3)\" = 0 ]"
  done < <(tail -n +2 /home/admin/new_hires.csv)
}
solve() { tail -n +2 new_hires.csv | while IFS=, read -r u name grp sh; do groupadd -f "$grp"; useradd -m -c "$name" -s "$sh" -G "$grp" "$u"; chage -d 0 "$u"; done; }
