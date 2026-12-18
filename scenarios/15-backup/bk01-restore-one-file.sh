ID=bk01; TOPIC=backup; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Restore one file from last week's backup"
DESC="/srv/app/conf/app.conf was overwritten with garbage by a bad deploy script.
Nightly backups of /srv/app are in /var/backups/app/ (one tar.gz per day).
Other files in /srv/app have legitimately changed since those backups.

The ticket in /home/admin/ticket.txt names the backup date to restore from.

Task: restore ONLY /srv/app/conf/app.conf, exactly as it was in that day's
backup. Do not touch any other file in /srv/app.

Check: sadcheck"
HINTS=("tar -tzf ARCHIVE lists the paths inside. Note whether they start with 'app/' or 'srv/app/'."
       "Extract one member only: tar -xzf ARCHIVE -C /srv app/conf/app.conf (use -C so the path lands in the right place). Extracting the whole archive would overwrite newer files.")
SOLUTION="tar -tzf /var/backups/app/app-DATE.tar.gz | grep app.conf     # app/conf/app.conf
sudo tar -xzf /var/backups/app/app-DATE.tar.gz -C /srv app/conf/app.conf
(DATE is in /home/admin/ticket.txt)"
setup() {
  local w; w=$(mktemp -d); mkdir -p /srv/app/conf /srv/app/data /var/backups/app $w/app/conf $w/app/data
  local n pick d i
  pick=$(( 3 + RANDOM % 7 ))
  for n in $(seq 14 -1 1); do
    d=$(date -d "-$n days" +%F)
    printf '# app config\nlisten=8080\nworkers=%s\nbuild=%s\n' "$(( 2 + RANDOM % 14 ))" "$(head -c 5 /dev/urandom | od -An -tx1 | tr -d ' \n')" > $w/app/conf/app.conf
    echo "retention=$n" > $w/app/conf/other.conf
    echo "notes as of $d" > $w/app/data/notes.txt
    tar -czf /var/backups/app/app-$d.tar.gz -C $w app
    touch -d "$d 02:00" /var/backups/app/app-$d.tar.gz
    [ "$n" = "$pick" ] && { md5sum < $w/app/conf/app.conf | cut -d' ' -f1 > "$SAD/expected_sum"; echo "$d" > "$SAD/pickdate"; }
  done
  cp $w/app/conf/other.conf /srv/app/conf/other.conf
  echo "current notes $(date +%s)" > /srv/app/data/notes.txt
  echo "new-feature=on" > /srv/app/data/features.txt
  echo "!!! GARBAGE FROM BAD DEPLOY !!!" > /srv/app/conf/app.conf
  chown -R admin: /srv/app
  rm -rf $w
  printf 'Ticket 4411: deploy broke app.conf.\nRestore it as it was in the backup dated %s.\n' "$(cat $SAD/pickdate)" > /home/admin/ticket.txt
  chown admin: /home/admin/ticket.txt
  ( find /srv/app -type f ! -name app.conf | sort | xargs sha256sum; find /var/backups/app -type f | sort | xargs sha256sum ) > "$SAD/others.sha"
  find /srv/app | sort > "$SAD/tree.lst"
}
check() {
  need "app.conf matches the requested day's backup" bash -c '[ "$(md5sum < /srv/app/conf/app.conf | cut -d" " -f1)" = "$(cat /root/.sad/expected_sum)" ]'
  need "other files in /srv/app are untouched" bash -c 'cd /; sha256sum -c --status /root/.sad/others.sha && [ "$(find /srv/app | sort)" = "$(cat /root/.sad/tree.lst)" ]'
}
solve() { tar -xzf /var/backups/app/app-$(cat $SAD/pickdate).tar.gz -C /srv app/conf/app.conf; }
