ID=sh02; TOPIC=scripting; LEVEL=medium; TYPE=do; TIME=25
TITLE="Write provision: an idempotent setup script"
DESC="New teammates are added by editing /etc/provision/users.txt. Each non-blank,
non-comment line (comments start with #) is: <username> <group>

Task: create an executable /usr/local/bin/provision (no arguments) that reads
that file and makes the system match it:
  - group <group> exists
  - user <username> exists with home /home/<username>, shell /bin/bash and
    primary group <group> (fix the primary group if the user already exists
    with a different one)
  - directory /srv/projects/<username> exists, owner <username>:<group>,
    mode 750
  - /etc/provision/managed.conf contains the line 'user=<username>' exactly once
Running it a second time must change nothing and exit 0 (safe to run from cron).

Check: sadcheck (runs your script twice, then again after adding a user)"
HINTS=("Test before you act: getent group NAME, id USER, grep -qxF 'line' FILE. 'install -d -o U -g G -m 750 DIR' is idempotent."
       "Read the file with: while read -r user group _; do ...; done < file. Skip blank lines and lines starting with #. usermod -g fixes an existing user's primary group.")
SOLUTION="#!/bin/bash
set -euo pipefail
CONF=/etc/provision/managed.conf; touch \"\$CONF\"
while read -r user group _; do
  [[ -z \${user:-} || \$user == \\#* ]] && continue
  getent group \"\$group\" >/dev/null || groupadd \"\$group\"
  if id \"\$user\" >/dev/null 2>&1; then usermod -g \"\$group\" \"\$user\"
  else useradd -m -g \"\$group\" -s /bin/bash \"\$user\"; fi
  install -d -o \"\$user\" -g \"\$group\" -m 750 \"/srv/projects/\$user\"
  grep -qxF \"user=\$user\" \"\$CONF\" || echo \"user=\$user\" >> \"\$CONF\"
done < /etc/provision/users.txt"
setup() {
  mkdir -p /etc/provision /srv/projects
  groupadd legacy; useradd -m -g legacy -s /bin/bash dana
  cat > /etc/provision/users.txt <<'TXT'
# username group
alice  engineering
bob    engineering

dana   ops
# carol  design   (not yet)
TXT
  cp /etc/provision/users.txt "$SAD/users.orig"
}
check() {
  local P=/usr/local/bin/provision CONF=/etc/provision/managed.conf
  [ -x $P ] || { bad "$P is missing or not executable"; return; }
  # reset any state left by an earlier check run
  userdel -r qa-extra >/dev/null 2>&1; groupdel qa-grp >/dev/null 2>&1; rm -rf /srv/projects/qa-extra
  cp "$SAD/users.orig" /etc/provision/users.txt
  [ -f $CONF ] && grep -v '^user=qa-extra$' $CONF > $CONF.t && cat $CONF.t > $CONF; rm -f $CONF.t
  snap() { { getent passwd alice bob dana qa-extra; getent group engineering ops qa-grp; stat -c '%n %U:%G %a' /srv/projects/*; cat $CONF; } 2>&1; }
  timeout 20 $P >/dev/null 2>&1; local r1=$?
  local s1; s1=$(snap)
  timeout 20 $P >/dev/null 2>&1; local r2=$?
  local s2; s2=$(snap)
  if [ $r1 -eq 0 ] && [ $r2 -eq 0 ]; then ok "exits 0 on first and second run"; else bad "provision must exit 0 on both runs (got $r1, $r2)"; fi
  [ "$s1" = "$s2" ] && ok "second run changes nothing" || bad "state differs after the second run"
  need "alice, bob, dana exist with correct primary groups" bash -c '[ "$(id -gn alice)" = engineering ] && [ "$(id -gn bob)" = engineering ] && [ "$(id -gn dana)" = ops ]'
  need "home dirs and bash shell set" bash -c '[ -d /home/alice ] && [ "$(getent passwd alice | cut -d: -f7)" = /bin/bash ]'
  need "project dirs are owner:group with mode 750" bash -c '[ "$(stat -c "%U:%G %a" /srv/projects/alice)" = "alice:engineering 750" ] && [ "$(stat -c "%U:%G %a" /srv/projects/dana)" = "dana:ops 750" ]'
  need "managed.conf has each user exactly once" bash -c 'for u in alice bob dana; do [ "$(grep -cxF "user=$u" /etc/provision/managed.conf)" = 1 ] || exit 1; done'
  need "comments and blank lines were ignored" bash -c '! getent passwd carol && ! grep -q "^user=#" /etc/provision/managed.conf'
  printf 'qa-extra qa-grp\n' >> /etc/provision/users.txt
  timeout 20 $P >/dev/null 2>&1; local r3=$?
  timeout 20 $P >/dev/null 2>&1; local r4=$?
  need "a newly added user is provisioned (new group too)" bash -c '[ "$(id -gn qa-extra)" = qa-grp ] && [ "$(stat -c "%U:%G %a" /srv/projects/qa-extra)" = "qa-extra:qa-grp 750" ] && [ "$(grep -cxF user=qa-extra /etc/provision/managed.conf)" = 1 ]'
  [ $r3 -eq 0 ] && [ $r4 -eq 0 ] && ok "still exits 0 after adding a user" || bad "provision failed after adding a user"
  userdel -r qa-extra >/dev/null 2>&1; groupdel qa-grp >/dev/null 2>&1; rm -rf /srv/projects/qa-extra; cp "$SAD/users.orig" /etc/provision/users.txt
}
solve() {
  cat > /usr/local/bin/provision <<'SH'
#!/bin/bash
set -euo pipefail
CONF=/etc/provision/managed.conf
touch "$CONF"
while read -r user group _; do
  [[ -z ${user:-} || $user == \#* ]] && continue
  getent group "$group" >/dev/null || groupadd "$group"
  if id "$user" >/dev/null 2>&1; then usermod -g "$group" "$user"
  else useradd -m -g "$group" -s /bin/bash "$user"; fi
  install -d -o "$user" -g "$group" -m 750 "/srv/projects/$user"
  grep -qxF "user=$user" "$CONF" || echo "user=$user" >> "$CONF"
done < /etc/provision/users.txt
SH
  chmod 755 /usr/local/bin/provision
}
