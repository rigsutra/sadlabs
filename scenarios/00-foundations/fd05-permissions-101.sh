ID=fd05; TOPIC=foundations; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Permissions 101: lock things down and hand one over"
DESC="Three files in /home/admin have the wrong permissions or owner.

Task:
  1. ~/deploy.sh must be readable, writable and executable by its OWNER only (mode 700).
  2. ~/secret.txt must be readable and writable by its owner only (mode 600).
  3. ~/shared.txt must be owned by the user 'bob' (keep its group as it is).

Check: sadcheck

Commands that help:
  ls -l FILE          show mode and owner (-rwxr-xr-x admin admin ...)
  chmod 700 FILE      set permissions with numbers (r=4 w=2 x=1, owner/group/others)
  chmod u+x FILE      or with letters
  sudo chown USER FILE   change the owner (changing owners needs root)"
HINTS=("The three digits of a mode are owner, group, others. 7=rwx, 6=rw-, 0=---.")
SOLUTION="chmod 700 ~/deploy.sh; chmod 600 ~/secret.txt; sudo chown bob ~/shared.txt.
Modes are 3 digits (owner, group, others), each the sum of r=4, w=2, x=1. Only root can give a file
away, hence sudo. Verify with ls -l."
setup() {
  id bob >/dev/null 2>&1 || useradd -m -s /bin/bash bob
  cd /home/admin
  printf '#!/bin/bash\necho deploying\n' > deploy.sh; echo "api-key=$RANDOM$RANDOM" > secret.txt; echo "team notes" > shared.txt
  chown admin:admin deploy.sh secret.txt shared.txt
  chmod 644 deploy.sh; chmod 644 secret.txt; chmod 664 shared.txt
}
check() {
  need "deploy.sh is mode 700 and owned by admin" bash -c '[ "$(stat -c "%a %U" /home/admin/deploy.sh)" = "700 admin" ]'
  need "secret.txt is mode 600 and owned by admin" bash -c '[ "$(stat -c "%a %U" /home/admin/secret.txt)" = "600 admin" ]'
  need "shared.txt is owned by bob (group admin)" bash -c '[ "$(stat -c "%U:%G" /home/admin/shared.txt)" = "bob:admin" ]'
}
solve() { chmod 700 deploy.sh; chmod 600 secret.txt; chown bob shared.txt; }
