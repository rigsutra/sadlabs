ID=st02; TOPIC=storage; LEVEL=medium; TYPE=fix; TIME=15
TITLE="Disk has space, but no new files can be created"
DESC="'touch /srv/cache/test' fails with 'No space left on device', but df -h says
the disk is mostly empty. Puzzling.

Task: make it possible to create files on /srv/cache again (we need at least
500 free). Keep /srv/cache/config.json.

Check: sadcheck"
HINTS=("Space isn't the only thing a filesystem can run out of. Try 'df -i'."
       "Which directory has the most entries? for d in /srv/cache/*/*; do echo \"\$(find \$d | wc -l) \$d\"; done")
SOLUTION="'df -i' shows 100% inode usage. Millions of tiny files (here: old PHP session files in
/srv/cache/php/sessions) use one inode each. Delete them: find /srv/cache/php/sessions -type f -delete
(rm * fails with 'argument list too long'). Long term: a cleanup cron or systemd-tmpfiles."
setup() {
  mkdisk /srv/cache 32 -N 4096
  echo '{"ttl": 300}' > /srv/cache/config.json
  mkdir -p /srv/cache/php/sessions /srv/cache/img
  for i in $(seq 1 30); do echo x > /srv/cache/img/thumb$i.png; done
  (cd /srv/cache/php/sessions && seq 1 5000 | xargs -n 500 sh -c 'for i; do echo s > sess_$i; done' _ 2>/dev/null) || true
}
check() {
  need "config.json kept" test -f /srv/cache/config.json
  need "at least 500 free inodes" bash -c '[ $(df --output=iavail /srv/cache | tail -1 | tr -dc 0-9) -ge 500 ]'
}
solve() { find /srv/cache/php/sessions -type f -delete; }
