ID=sc01; TOPIC=security; LEVEL=medium; TYPE=fix; TIME=15
TITLE="A backdoor SUID binary"
DESC="An attacker left a way to get root: somewhere on the system there is ONE
non-standard binary with the SUID bit set that lets any user run commands as root.

Task: write its absolute path to /home/admin/mysolution and remove its SUID bit
(you may also delete it).

Check: sadcheck"
HINTS=("find / -xdev -perm -4000 -type f 2>/dev/null lists SUID files. Which one doesn't belong?"
       "Compare against what packages own: dpkg -S <path> fails for files no package installed.")
SOLUTION="find / -xdev -perm -4000 -type f 2>/dev/null | xargs -r dpkg -S 2>&1 | grep 'no path found'
-> /usr/local/lib/.fonts/fc-update, a copy of 'find' (find . -exec /bin/sh -p \; gives a root shell, see GTFOBins).
chmod u-s it, or delete it."
setup() {
  mkdir -p /usr/local/lib/.fonts; cp /usr/bin/find /usr/local/lib/.fonts/fc-update; chmod 4755 /usr/local/lib/.fonts/fc-update
  expect /usr/local/lib/.fonts/fc-update
}
check() {
  check_answer
  need "no SUID bit on it" bash -c '[ ! -u /usr/local/lib/.fonts/fc-update ]'
}
solve() { echo /usr/local/lib/.fonts/fc-update > /home/admin/mysolution; chmod u-s /usr/local/lib/.fonts/fc-update; }
