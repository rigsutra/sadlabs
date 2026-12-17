ID=st01; TOPIC=storage; LEVEL=easy; TYPE=fix; TIME=10
TITLE="No space left on device"
DESC="The app stores data on its own volume mounted at /var/lib/app. Writes now
fail with 'No space left on device'.

Task: free at least 20 MB on /var/lib/app. /var/lib/app/data/ holds the real
database and must stay untouched.

Check: sadcheck"
HINTS=("df -h /var/lib/app, then 'du -ah /var/lib/app | sort -h | tail'."
       "'du' only shows what you ask for. Hidden directories (starting with '.') count too: 'ls -la'.")
SOLUTION="du -ah --max-depth=2 /var/lib/app | sort -h shows a hidden .tmp directory full of old core
dumps. Delete those (rm /var/lib/app/.tmp/core.*). Never delete files you haven't identified."
setup() {
  mkdisk /var/lib/app 64
  mkdir -p /var/lib/app/data /var/lib/app/.tmp
  dd if=/dev/urandom of=/var/lib/app/data/important.db bs=1M count=5 status=none
  md5sum /var/lib/app/data/important.db > /root/.sad/db.md5
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do dd if=/dev/zero of=/var/lib/app/.tmp/core.$((1000+i)) bs=1M count=4 status=none 2>/dev/null; done
  dd if=/dev/zero of=/var/lib/app/.tmp/core.big bs=1M count=100 status=none 2>/dev/null
}
check() {
  need "database untouched" md5sum -c --quiet /root/.sad/db.md5
  need "at least 20 MB free on /var/lib/app" bash -c '[ $(df -BM --output=avail /var/lib/app | tail -1 | tr -dc 0-9) -ge 20 ]'
}
solve() { rm -f /var/lib/app/.tmp/core.*; }
