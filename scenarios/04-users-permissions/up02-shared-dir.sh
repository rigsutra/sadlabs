ID=up02; TOPIC=users-permissions; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Team folder where everyone overwrites everyone"
DESC="alice and bob (group 'apollo') share /srv/projects/apollo. Today:
  - files one of them creates can't be edited by the other
  - new files get the creator's personal group, not 'apollo'
  - carol (not on the team) can read everything

Task: fix /srv/projects/apollo so that any file alice or bob creates there,
with their normal umask (022), is owned by group apollo and editable by the
other. Users outside apollo must have no access at all.

Check: sadcheck"
HINTS=("The setgid bit on a directory makes new files inherit the directory's group: chmod g+s."
       "umask 022 strips group-write. A DEFAULT ACL overrides that for new files: setfacl -d -m g::rwx")
SOLUTION="chgrp -R apollo /srv/projects/apollo
chmod 2770 /srv/projects/apollo            # setgid + no access for others
setfacl -R -m g::rwX /srv/projects/apollo
setfacl -d -m g::rwx,o::- /srv/projects/apollo  # default ACL: new files group-writable"
setup() {
  groupadd apollo; for u in alice bob carol; do useradd -m -s /bin/bash $u; done
  usermod -aG apollo alice; usermod -aG apollo bob
  mkdir -p /srv/projects/apollo; chmod 755 /srv/projects/apollo
  echo "plan v1" > /srv/projects/apollo/plan.txt; chown alice:alice /srv/projects/apollo/plan.txt
}
check() {
  rm -f /srv/projects/apollo/.t-*
  need "alice can create a file (umask 022)" sudo -u alice bash -c 'umask 022; echo a > /srv/projects/apollo/.t-a'
  need "new file belongs to group apollo" bash -c '[ "$(stat -c %G /srv/projects/apollo/.t-a)" = apollo ]'
  need "bob can edit alice's new file" sudo -u bob bash -c 'echo b >> /srv/projects/apollo/.t-a'
  need "bob can create, alice can edit" bash -c "sudo -u bob bash -c 'umask 022; echo b > /srv/projects/apollo/.t-b' && sudo -u alice bash -c 'echo a >> /srv/projects/apollo/.t-b'"
  need "carol cannot list the directory" bash -c '! sudo -u carol ls /srv/projects/apollo'
  rm -f /srv/projects/apollo/.t-*
}
solve() { chgrp -R apollo /srv/projects/apollo; chmod 2770 /srv/projects/apollo; setfacl -R -m g::rwX /srv/projects/apollo; setfacl -d -m g::rwx,o::- /srv/projects/apollo; }
