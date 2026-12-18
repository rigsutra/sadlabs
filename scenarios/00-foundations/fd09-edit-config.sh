ID=fd09; TOPIC=foundations; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Edit a config file: change the right port, nothing else"
DESC="/etc/webapp/webapp.ini is an INI file with sections like [server] and [database].
Both [server] and [database] contain a line 'port = 8080'.

Task (edit the file with sudo and an editor such as nano or vim):
  1. In the [server] section ONLY, change port to 9090. [database] must keep its port.
  2. Set debug to false (it is currently true).
  3. Keep every comment line (starting with #) exactly as it is.

Check: sadcheck

Commands that help:
  cat -n FILE        show the file with line numbers
  sudo nano FILE     edit as root (Ctrl+O saves, Ctrl+X quits)
  sudo vim FILE      or vim (i insert, Esc then :wq saves and quits)
  grep -n port FILE  find the lines to change
  cp FILE FILE.bak   make a backup before editing"
HINTS=("Make a backup first: sudo cp /etc/webapp/webapp.ini /etc/webapp/webapp.ini.bak. Edit by hand; a blind global replace would change both ports.")
SOLUTION="Open the file with 'sudo nano /etc/webapp/webapp.ini'. Change 'port = 8080' only under [server] and
set 'debug = false'. Always look at the context before replacing (the same key can live in several
sections), and make a backup first. Scripted alternative:
  sudo sed -i '/^\\[server\\]/,/^\\[/ s/^port *=.*/port = 9090/' /etc/webapp/webapp.ini"
setup() {
  mkdir -p /etc/webapp
  cat > /etc/webapp/webapp.ini <<'C'
# webapp configuration
# Do not commit passwords to this file

[server]
# port the app listens on
host = 0.0.0.0
port = 8080
debug = true

[database]
# database connection
host = db.internal
port = 8080
name = webapp
C
  grep '^#' /etc/webapp/webapp.ini | md5sum > "$SAD/comments.md5"
}
ini() { awk -F' *= *' -v s="[$1]" -v k="$2" '/^\[/{cur=$0} cur==s && $1==k {print $2}' /etc/webapp/webapp.ini; }
check() {
  need "[server] port is 9090" bash -c "$(declare -f ini); [ \"\$(ini server port)\" = 9090 ]"
  need "[database] port is still 8080" bash -c "$(declare -f ini); [ \"\$(ini database port)\" = 8080 ]"
  need "debug is false" bash -c "$(declare -f ini); [ \"\$(ini server debug)\" = false ]"
  need "comment lines unchanged" bash -c '[ "$(grep "^#" /etc/webapp/webapp.ini | md5sum)" = "$(cat '"$SAD"'/comments.md5)" ]'
}
solve() { sed -i '/^\[server\]/,/^\[database\]/ { s/^port *=.*/port = 9090/; s/^debug *=.*/debug = false/ }' /etc/webapp/webapp.ini; }
