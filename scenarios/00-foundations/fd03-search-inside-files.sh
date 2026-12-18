ID=fd03; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=10
TITLE="Search inside files: which database host is really configured?"
DESC="The app reads its settings from several files in /etc/myapp/ (all ending in .conf).
The key db_host appears in more than one place, but some of those lines are
commented out (they start with #) and are ignored by the app.

Task: find the value of db_host on the ACTIVE (not commented-out) line and write only
that value to /home/admin/mysolution.

Check: sadcheck

Commands that help:
  ls /etc/myapp         list the files
  grep db_host FILE     show lines containing a word
  grep -r WORD DIR      search every file under a directory
  grep -rn WORD DIR     also show file name and line number
  grep -v '^#'          hide lines that start with #"
HINTS=("grep -rn db_host /etc/myapp shows every match with its file and line number.")
SOLUTION="grep -rn db_host /etc/myapp lists all matches; the active one is the line that does not begin
with '#'. You can filter: grep -rh '^db_host' /etc/myapp. Then copy the value after the '='."
setup() {
  local h="db-$(shuf -n1 -e alpha bravo delta echo sierra tango)-$(shuf -i 10-99 -n1).internal"
  rm -rf /etc/myapp; mkdir -p /etc/myapp
  cat > /etc/myapp/app.conf <<C
# Main application settings
name = myapp
port = 8080
# db_host = db-legacy.internal
# db_port = 5432
C
  cat > /etc/myapp/database.conf <<C
# Database settings
# db_host = db-old-$RANDOM.internal
db_host = $h
db_port = 5432
db_user = myapp
C
  cat > /etc/myapp/cache.conf <<C
# Cache settings (db_host here is only mentioned in this comment)
cache_host = cache.internal
cache_ttl = 300
C
  expect "$h"
}
check() { check_answer; }
solve() { grep -rh '^db_host' /etc/myapp | sed 's/.*= *//' > mysolution; }
