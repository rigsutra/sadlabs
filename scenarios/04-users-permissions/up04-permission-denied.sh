ID=up04; TOPIC=users-permissions; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Permission denied on a script that is 755"
DESC="As admin, running /opt/tools/bin/healthcheck says 'Permission denied'.
'ls -l /opt/tools/bin/healthcheck' looks fine to the person who filed the ticket.

Task: let any user run /opt/tools/bin/healthcheck (it should print HEALTHY).
No world-writable files or directories (no chmod 777!).

Check: sadcheck"
HINTS=("To reach a file you need execute (x) permission on EVERY directory in its path. Try 'namei -l /opt/tools/bin/healthcheck'.")
SOLUTION="'namei -l /opt/tools/bin/healthcheck' shows /opt/tools is drwxr-----: no 'x' for others, so
the path can't be traversed. The script also lacks read for others (bash needs to READ a script).
chmod o+x /opt/tools; chmod 755 /opt/tools/bin/healthcheck."
setup() {
  mkdir -p /opt/tools/bin
  printf '#!/bin/bash\necho HEALTHY\n' > /opt/tools/bin/healthcheck
  chmod 744 /opt/tools; chmod 755 /opt/tools/bin; chmod 711 /opt/tools/bin/healthcheck
}
check() {
  need "admin can run it" bash -c '[ "$(sudo -u admin /opt/tools/bin/healthcheck)" = HEALTHY ]'
  need "nothing world-writable under /opt/tools" bash -c '[ -z "$(find /opt/tools -perm -o+w)" ]'
}
solve() { chmod 755 /opt/tools /opt/tools/bin/healthcheck; }
