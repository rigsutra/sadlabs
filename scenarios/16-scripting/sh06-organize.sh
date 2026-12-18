ID=sh06; TOPIC=scripting; LEVEL=easy; TYPE=do; TIME=20
TITLE="Write organize: file photos by date safely"
DESC="/home/admin/photos is a dump of camera files named IMG_YYYYMMDD_<rest>.jpg,
for example 'IMG_20240315_beach day.jpg' (names may contain spaces).

Task: create an executable /usr/local/bin/organize:
  organize DIR
For every file directly inside DIR matching IMG_<8 digits>_<rest>.jpg, move it
to DIR/YYYY/MM/DD/<rest>.jpg (so the example becomes 2024/03/15/beach day.jpg),
creating directories as needed. Other files are left alone. NEVER overwrite: if
the target already exists, leave the source where it is and write a warning
containing the word 'skip' to stderr. Exit 0 either way; running it twice is
harmless. Missing argument or DIR not a directory: usage on stderr, exit 2.

Check: sadcheck"
HINTS=("A bash regex does the parsing: [[ \$name =~ ^IMG_([0-9]{4})([0-9]{2})([0-9]{2})_(.+)\\.jpg\$ ]] and then \${BASH_REMATCH[1]} ...",
       "Loop with for f in \"\$DIR\"/*; do, quote everything, and use mv -n or test -e before moving.")
SOLUTION="#!/bin/bash
[ -d \"\${1:-}\" ] || { echo 'usage: organize DIR' >&2; exit 2; }
for f in \"\$1\"/*; do
  [ -f \"\$f\" ] || continue; n=\${f##*/}
  [[ \$n =~ ^IMG_([0-9]{4})([0-9]{2})([0-9]{2})_(.+)\\.jpg\$ ]] || continue
  t=\"\$1/\${BASH_REMATCH[1]}/\${BASH_REMATCH[2]}/\${BASH_REMATCH[3]}\"
  [ -e \"\$t/\${BASH_REMATCH[4]}.jpg\" ] && { echo \"skip: \$n exists\" >&2; continue; }
  mkdir -p \"\$t\" && mv -- \"\$f\" \"\$t/\${BASH_REMATCH[4]}.jpg\"
done"
setup() {
  mkdir -p /home/admin/photos; cd /home/admin/photos
  for n in "IMG_20240315_beach day.jpg" "IMG_20240315_dinner.jpg" "IMG_20231231_new year's eve.jpg" "IMG_20240401_cat (2).jpg" "notes.txt"; do echo "$n" > "$n"; done
  chown -R admin: /home/admin/photos
}
check() {
  local O=/usr/local/bin/organize d rc
  [ -x $O ] || { bad "$O is missing or not executable"; return; }
  d=$(mktemp -d); mkdir -p "$d/in dir/2024/03/15"
  cd "$d/in dir"
  for n in "IMG_20240315_beach day.jpg" "IMG_20240315_dinner.jpg" "IMG_20231231_new year's eve.jpg" "IMG_2024_bad.jpg" "IMG_20240401_x.png" "notes.txt"; do echo "$n" > "$n"; done
  echo PRECIOUS > "2024/03/15/dinner.jpg"
  timeout 10 $O "$d/in dir" >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 0 ] && ok "exit 0" || bad "organize should exit 0 (got $rc)"
  [ "$(cat "2024/03/15/beach day.jpg" 2>/dev/null)" = "IMG_20240315_beach day.jpg" ] && [ ! -e "IMG_20240315_beach day.jpg" ] && ok "file with spaces moved to YYYY/MM/DD/<rest>.jpg" || bad "'beach day.jpg' was not moved to 2024/03/15/"
  [ "$(cat "2023/12/31/new year's eve.jpg" 2>/dev/null)" = "IMG_20231231_new year's eve.jpg" ] && ok "second date handled, apostrophe in name ok" || bad "'new year's eve.jpg' was not moved to 2023/12/31/"
  [ "$(cat 2024/03/15/dinner.jpg)" = PRECIOUS ] && [ -e IMG_20240315_dinner.jpg ] && grep -qi skip "$d/err" && ok "existing target not overwritten; source kept; 'skip' warning on stderr" || bad "existing target must not be overwritten (source kept, 'skip' warning on stderr)"
  [ -e IMG_2024_bad.jpg ] && [ -e IMG_20240401_x.png ] && [ -e notes.txt ] && ok "non-matching files left alone" || bad "files that do not match the pattern must not be touched"
  timeout 10 $O "$d/in dir" >/dev/null 2>&1; rc=$?
  [ $rc -eq 0 ] && [ -e "2024/03/15/beach day.jpg" ] && ok "second run is harmless" || bad "second run failed or lost files"
  timeout 10 $O >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "no argument: usage, exit 2" || bad "no argument should print usage and exit 2"
  timeout 10 $O "$d/nope" >/dev/null 2>"$d/err"; rc=$?
  [ $rc -eq 2 ] && [ -s "$d/err" ] && ok "not a directory: usage, exit 2" || bad "non-directory should print usage and exit 2"
  cd /; rm -rf "$d"
}
solve() {
  cat > /usr/local/bin/organize <<'SH'
#!/bin/bash
[ -d "${1:-}" ] || { echo 'usage: organize DIR' >&2; exit 2; }
for f in "$1"/*; do
  [ -f "$f" ] || continue
  n=${f##*/}
  [[ $n =~ ^IMG_([0-9]{4})([0-9]{2})([0-9]{2})_(.+)\.jpg$ ]] || continue
  t="$1/${BASH_REMATCH[1]}/${BASH_REMATCH[2]}/${BASH_REMATCH[3]}"
  dest="$t/${BASH_REMATCH[4]}.jpg"
  if [ -e "$dest" ]; then echo "skip: $n (target exists)" >&2; continue; fi
  mkdir -p "$t" && mv -- "$f" "$dest"
done
exit 0
SH
  chmod 755 /usr/local/bin/organize
}
