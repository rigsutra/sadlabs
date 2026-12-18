ID=bk03; TOPIC=backup; LEVEL=medium; TYPE=do; TIME=20
TITLE="Which backup is corrupt? Then redo it"
DESC="/var/backups/site/ holds eight dated archives (site-DATE.tar.gz) of /srv/site.
A restore test just failed: one of them is truncated/corrupt and nobody knows which.

Task:
  1. Find the corrupt archive and write its file name (just the name) to
     /home/admin/mysolution.
  2. Replace it with a fresh, good backup of /srv/site made now, using the same
     file name. Leave the other archives alone.

Check: sadcheck"
HINTS=("gzip -t FILE tests a gzip file without extracting; tar -tzf FILE >/dev/null also reads the whole archive. Loop over the directory and look at exit codes.")
HINTS+=("tar -czf /var/backups/site/NAME -C /srv site   (the same layout as the other archives: check with tar -tzf).")
SOLUTION="for f in /var/backups/site/*.tar.gz; do gzip -t \$f 2>/dev/null || echo \$f; done     # find the bad one
bad=<that file>; basename \$bad > /home/admin/mysolution
sudo tar -czf \$bad -C /srv site && gzip -t \$bad && tar -tzf \$bad | head"
setup() {
  local b=/var/backups/site n d bad i; mkdir -p $b /srv/site/uploads /srv/site/html
  echo "<h1>Site</h1>" > /srv/site/html/index.html
  bad=$(( 1 + RANDOM % 8 ))
  for n in $(seq 8 -1 1); do
    d=$(date -d "-$n days" +%F)
    head -c 150000 /dev/urandom > /srv/site/uploads/photo-$n.bin
    tar -czf $b/site-$d.tar.gz -C /srv site
    if [ "$n" = "$bad" ]; then
      echo "site-$d.tar.gz" > "$SAD/expected"; chmod 600 "$SAD/expected"
      head -c $(( $(stat -c %s $b/site-$d.tar.gz) * 6 / 10 )) $b/site-$d.tar.gz > $b/t && mv $b/t $b/site-$d.tar.gz
    fi
    touch -d "$d 02:00" $b/site-$d.tar.gz
  done
  local m; m=live-$(head -c 4 /dev/urandom | od -An -tx1 | tr -d ' \n').txt
  echo "created after the last backup" > /srv/site/uploads/$m; echo "$m" > "$SAD/marker"
  date +%s > "$SAD/ts"; sleep 1
  ( cd $b; ls | grep -v "$(cut -d. -f1 < $SAD/expected | sed 's/$//')" | xargs sha256sum ) > "$SAD/others.sha"
  chown -R admin: /srv/site /var/backups/site
}
check() {
  check_answer
  local f="/var/backups/site/$(cat "$SAD/expected")"
  need "replacement archive exists" test -f "$f"
  need "all archives pass gzip -t" bash -c 'for f in /var/backups/site/*.tar.gz; do gzip -t "$f" || exit 1; done'
  need "all archives list cleanly with tar" bash -c 'for f in /var/backups/site/*.tar.gz; do tar -tzf "$f" >/dev/null || exit 1; done'
  need "replacement was made now (after the task started)" bash -c '[ "$(stat -c %Y "'"$f"'")" -gt "$(cat /root/.sad/ts)" ]'
  need "replacement is a fresh backup of /srv/site (has the newest file)" bash -c 'tar -tzf "'"$f"'" | grep -q "$(cat /root/.sad/marker)"'
  need "the other seven archives were not touched" bash -c 'cd /var/backups/site && sha256sum -c --status /root/.sad/others.sha && [ "$(ls | wc -l)" = 8 ]'
}
solve() {
  local f; for f in /var/backups/site/*.tar.gz; do gzip -t "$f" 2>/dev/null || { basename "$f" > /home/admin/mysolution; tar -czf "$f" -C /srv site; }; done
}
