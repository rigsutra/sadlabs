ID=lb07; TOPIC=linux-bash; LEVEL=medium; TYPE=fix; TIME=15
TITLE="The backup script that skips files"
DESC="/usr/local/bin/backup-uploads copies /srv/uploads into /backup/uploads.
It reports 'backup done', but some files never arrive and there are errors.

Task: fix the script so that running it copies EVERY file from /srv/uploads
(byte-for-byte, same names) into /backup/uploads.

Check: sadcheck (it empties /backup/uploads and runs your script)"
HINTS=("Look at the file names in /srv/uploads. What does the shell do to unquoted \$(ls ...)?"
       "Never loop over \$(ls). Use a glob: for f in \"\$SRC\"/*; do ... and quote every variable.")
SOLUTION="Word-splitting and globbing break names with spaces, '*', or a leading '-'. Use:
  for f in \"\$SRC\"/*; do cp -- \"\$f\" \"\$DEST\"/; done
Or 'cp -a \"\$SRC\"/. \"\$DEST\"/'. Run shellcheck on scripts to catch this class of bug."
setup() {
  mkdir -p /srv/uploads
  cd /srv/uploads
  for n in "q3 report.pdf" "invoice-001.txt" "photo (1).jpg" "-rf" "notes*.md" "weird  double space.txt" "normal.txt" "naïve café.txt"; do
    head -c 500 /dev/urandom > "./$n"
  done
  cat > /usr/local/bin/backup-uploads <<'SH'
#!/bin/bash
SRC=/srv/uploads
DEST=/backup/uploads
mkdir -p $DEST
for f in $(ls $SRC); do
  cp $SRC/$f $DEST/
done
echo "backup done"
SH
  chmod 755 /usr/local/bin/backup-uploads
}
check() {
  rm -rf /backup/uploads; mkdir -p /backup/uploads
  /usr/local/bin/backup-uploads >/dev/null 2>&1
  if diff <(cd /srv/uploads && find . -type f -exec md5sum {} + | sort) <(cd /backup/uploads && find . -type f -exec md5sum {} + | sort) >/dev/null; then
    ok "all files copied correctly"; else bad "backup does not match /srv/uploads"; fi
}
solve() {
  cat > /usr/local/bin/backup-uploads <<'SH'
#!/bin/bash
SRC=/srv/uploads
DEST=/backup/uploads
mkdir -p "$DEST"
for f in "$SRC"/*; do
  cp -- "$f" "$DEST"/
done
echo "backup done"
SH
}
