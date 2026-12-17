ID=lb09; TOPIC=linux-bash; LEVEL=medium; TYPE=do; TIME=15
TITLE="No ls, no find, no sudo"
DESC="On this locked-down box 'ls', 'find', 'tree' and 'du' are not available to you,
and you have no sudo.

Somewhere under /home/admin/archive there is exactly one file whose name ends
in '.key'.

Task: write the absolute path of that file to /home/admin/mysolution.

Check: sadcheck"
HINTS=("The shell itself can list files: echo *  … and bash can recurse with 'shopt -s globstar'."
       "shopt -s globstar; echo /home/admin/archive/**/*.key")
SOLUTION="Shell globbing works without any external command:
  shopt -s globstar nullglob; printf '%s\\n' /home/admin/archive/**/*.key > ~/mysolution
Other options: 'printf \"%s\\n\" *', 'stat', 'python3 -c \"import os...\"'."
setup() {
  local base=/home/admin/archive d
  for i in $(seq 1 40); do for j in $(seq 1 8); do mkdir -p $base/y20$((10+i%15))/m$j/batch$((i*j%13)); done; done
  for i in $(seq 1 600); do d=$(ls -d $base/*/*/* | shuf -n1); echo data > "$d/rec-$RANDOM.txt"; done
  d=$(ls -d $base/*/*/* | shuf -n1); echo "-----BEGIN KEY-----" > "$d/.backup-$RANDOM.key"
  chown -R admin: $base
  expect "$(ls -d $base/*/*/*/.backup-*.key)"
  chmod 700 /usr/bin/ls /usr/bin/find /usr/bin/tree /usr/bin/du /usr/bin/dir /usr/bin/vdir
  rm -f /etc/sudoers.d/admin
}
check() { check_answer; }
solve() { shopt -s globstar dotglob; printf '%s\n' /home/admin/archive/**/*.key > /home/admin/mysolution; }
