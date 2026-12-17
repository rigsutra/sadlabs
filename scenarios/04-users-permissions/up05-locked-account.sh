ID=up05; TOPIC=users-permissions; LEVEL=medium; TYPE=fix; TIME=15
TITLE="The service account can't log in"
DESC="Jobs that run 'su - reporter -c ...' started failing overnight. Nobody
changed the password (it is still 'Report2026!').

Task: make 'reporter' usable again: 'su - reporter' with that password must
open a bash shell. Don't delete and recreate the user (its UID and files
must stay the same).

Check: sadcheck"
HINTS=("Check the account itself: 'chage -l reporter', 'passwd -S reporter', 'getent passwd reporter'."
       "There are three separate problems: password state, account expiry, and the login shell.")
SOLUTION="passwd -S reporter   -> L (locked: '!' prefix in /etc/shadow)   => usermod -U reporter
chage -l reporter    -> account expired                                => chage -E -1 reporter
getent passwd        -> shell /usr/sbin/nologin                         => usermod -s /bin/bash reporter"
setup() {
  useradd -m -s /bin/bash reporter; echo 'reporter:Report2026!' | chpasswd
  id -u reporter > /root/.sad/uid
  usermod -L reporter; chage -E 2025-01-01 reporter; usermod -s /usr/sbin/nologin reporter
}
check() {
  need "same UID" bash -c '[ "$(id -u reporter)" = "$(cat /root/.sad/uid)" ]'
  need "password unlocked" bash -c '[ "$(passwd -S reporter | cut -d" " -f2)" = P ]'
  need "account not expired" bash -c 'chage -l reporter | grep -q "Account expires.*: never" || [ $(date -d "$(chage -l reporter | sed -n "s/Account expires.*: //p")" +%s) -gt $(date +%s) ]'
  need "login shell is bash" bash -c '[ "$(getent passwd reporter | cut -d: -f7)" = /bin/bash ]'
  need "su - reporter works with the password" bash -c "printf 'Report2026!\n' | script -qc 'su - reporter -c \"echo LOGIN_OK\"' /dev/null | grep -q LOGIN_OK"
}
solve() { usermod -U reporter; chage -E -1 reporter; usermod -s /bin/bash reporter; }
