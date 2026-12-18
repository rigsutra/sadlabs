ID=bk02; TOPIC=backup; LEVEL=medium; TYPE=do; TIME=30
TITLE="Mirror a data tree with rsync"
DESC="/srv/data holds the shop's data: nested directories, files with different
owners and permissions, symlinks, hard-linked files, and cache/ directories that
must not be backed up. /backup/data already exists with stale content.

Task: write an executable script /usr/local/bin/mirror-data that makes
/backup/data an exact mirror of /srv/data:
  - preserves permissions, owners/groups, timestamps, symlinks and hard links
  - deletes files in /backup/data that no longer exist in /srv/data
  - never copies any directory named cache (at any depth)
Run it once yourself. The checker changes /srv/data and runs YOUR script again.

Check: sadcheck"
HINTS=("rsync -a is shorthand for -rlptgoD, but it does NOT include hard links (-H), and removing vanished files needs --delete. Mind the trailing slash on the source: 'src/' copies the contents.")
HINTS+=("--exclude='cache/' matches directories called cache at any depth. If a cache dir was already copied earlier, --delete-excluded removes it from the destination.")
SOLUTION="#!/bin/bash
rsync -aH --delete --delete-excluded --exclude='cache/' /srv/data/ /backup/data/
Then: chmod +x /usr/local/bin/mirror-data && sudo /usr/local/bin/mirror-data   (run as root so ownership is preserved)"
snap() { # dir -> metadata listing (no cache dirs; symlinks by target only)
  ( cd "$1" && find . -name cache -prune -o \( -type l -printf '%P|l|%l\n' -o -type d -printf '%P|d|%m|%u|%g|%T@\n' -o -printf '%P|%y|%m|%u|%g|%T@|%n\n' \) | sort
    find . -name cache -prune -o -type f -links +1 -printf '%i %P\n' | sort -n | awk '{a[$1]=a[$1]","$2} END{for(k in a)print "HL"a[k]}' | sort )
}
setup() {
  local s=/srv/data; mkdir -p $s/docs $s/uploads $s/bin $s/app/cache/sessions $s/cache $s/logs-old /backup/data/stale
  echo "order data $RANDOM" > $s/docs/readme.txt; echo "old $RANDOM" > $s/docs/old.txt
  printf '#!/bin/sh\necho tool\n' > $s/bin/tool.sh; chmod 755 $s/bin/tool.sh
  head -c 20000 /dev/urandom > $s/uploads/a.dat; ln $s/uploads/a.dat $s/uploads/a-hardlink.dat
  echo "secret $RANDOM" > $s/docs/secret.txt; chmod 600 $s/docs/secret.txt; chown admin:admin $s/docs/secret.txt
  echo "web $RANDOM" > $s/uploads/web.txt; chown www-data:www-data $s/uploads/web.txt; chmod 664 $s/uploads/web.txt
  echo x > $s/logs-old/l1.log
  ln -s /etc/hostname $s/abs-link; ln -s docs/readme.txt $s/rel-link; ln -s nowhere $s/dangling
  echo "cache $RANDOM" > $s/cache/big.tmp; echo s > $s/app/cache/sessions/s1
  local f; for f in $s/docs/*.txt $s/uploads/* $s/bin/tool.sh; do touch -d "$(( 5 + RANDOM % 300 )) days ago" "$f"; done
  find $s -type d -exec touch -d "$(( 2 + RANDOM % 30 )) days ago 10:00" {} +
  echo "stale" > /backup/data/obsolete.txt; echo s > /backup/data/stale/x
}
check() {
  need "/usr/local/bin/mirror-data exists and is executable" test -x /usr/local/bin/mirror-data
  [ -x /usr/local/bin/mirror-data ] || return
  local s=/srv/data d=/backup/data
  /usr/local/bin/mirror-data >/dev/null 2>&1
  need "first run: /backup/data matches /srv/data (type, mode, owner, mtime, links)" bash -c "$(declare -f snap); [ \"\$(snap $s)\" = \"\$(snap $d)\" ] && [ -n \"\$(snap $d)\" ]"
  need "stale files removed from the mirror" bash -c '! test -e /backup/data/obsolete.txt && ! test -e /backup/data/stale'
  need "no cache directory in the mirror" bash -c '[ -z "$(find /backup/data -name cache)" ]'
  # mutate the source, re-run the learner's script
  local t=$RANDOM
  rm -f $s/docs/old.txt; rm -rf $s/logs-old
  echo "new $t" > $s/docs/new-$t.txt; chown www-data:admin $s/docs/new-$t.txt; chmod 640 $s/docs/new-$t.txt
  chmod 600 $s/docs/readme.txt; touch -d '2020-01-01 10:00:00' $s/docs/readme.txt
  ln $s/uploads/web.txt $s/uploads/web-2.txt; echo more > $s/app/cache/junk; mkdir -p $s/deep/cache $s/deep/x; echo c > $s/deep/cache/c; echo y > $s/deep/x/y
  sleep 3
  /usr/local/bin/mirror-data >/dev/null 2>&1
  need "after changes: mirror still matches (new files, perms, hard links)" bash -c "$(declare -f snap); [ \"\$(snap $s)\" = \"\$(snap $d)\" ]"
  need "after changes: deleted files and dirs are gone from the mirror" bash -c '! test -e /backup/data/docs/old.txt && ! test -e /backup/data/logs-old'
  need "after changes: still no cache directories" bash -c '[ -z "$(find /backup/data -name cache)" ] && test -f /backup/data/deep/x/y'
}
solve() {
  printf '#!/bin/bash\nrsync -aH --delete --delete-excluded --exclude=cache/ /srv/data/ /backup/data/\n' > /usr/local/bin/mirror-data
  chmod +x /usr/local/bin/mirror-data; /usr/local/bin/mirror-data
}
