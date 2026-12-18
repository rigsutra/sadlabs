ID=bk05; TOPIC=backup; LEVEL=medium; TYPE=do; TIME=30
TITLE="Write a backup rotation script"
DESC="/var/backups/daily/ is filling the disk. Nobody has written a rotation job yet.

Task: write an executable script /usr/local/bin/rotate-backups that takes one
argument, a directory, and deletes old backups in it according to this policy.
It considers only regular files named *.tar.gz directly in that directory:
  - keep the 7 files with the newest modification times
  - also keep every file whose modification time falls on the 1st day of a month
  - delete all other *.tar.gz files
Other files (notes, *.tar, subdirectories and their content) are never touched.
File names can contain spaces. With a missing directory the script must exit non-zero.
Running it twice must give the same result as running it once.

Check: sadcheck (it builds its own fixture directories and runs your script on them)"
HINTS=("Don't parse ls. Use: find DIR -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\\0' | sort -z -rn  and read with 'while IFS= read -r -d \"\" rec'.")
HINTS+=("For each record split at the first space (\${rec#* } is the path, \${rec%% *} the epoch). Count the first 7; for the rest, delete unless: date -d \"@\$secs\" +%d equals 01. Quote every expansion and use rm --.")
SOLUTION="#!/bin/bash
dir=\$1; [ -d \"\$dir\" ] || { echo \"usage: rotate-backups DIR\" >&2; exit 1; }
i=0
while IFS= read -r -d '' rec; do
  secs=\${rec%% *}; f=\${rec#* }; secs=\${secs%.*}; i=\$((i+1))
  [ \$i -le 7 ] && continue
  [ \"\$(date -d \"@\$secs\" +%d)\" = 01 ] && continue
  rm -- \"\$f\"
done < <(find \"\$dir\" -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\\0' | sort -z -rn)"
setup() {
  mkdir -p /var/backups/daily; local n d
  for n in $(seq 1 45); do
    d=$(date -d "-$n days" +%F); head -c 2000 /dev/urandom > "/var/backups/daily/backup $d.tar.gz"
    touch -d "$d 12:00" "/var/backups/daily/backup $d.tar.gz"
  done
  echo "do not delete" > /var/backups/daily/README.txt
}
check() {
  need "/usr/local/bin/rotate-backups exists and is executable" test -x /usr/local/bin/rotate-backups
  [ -x /usr/local/bin/rotate-backups ] || return
  cat > /tmp/rotcheck.py <<'PY'
import os, sys, random, subprocess, tempfile, datetime, shutil
mode = sys.argv[1]
def build():
    base = tempfile.mkdtemp(prefix="rot fix ")
    d = os.path.join(base, "daily backups")
    os.mkdir(d)
    today = datetime.date.today()
    offs = random.sample(range(1, 150), 34)
    firsts = []
    for k in (2, 3, 4):
        m = (today.replace(day=1) - datetime.timedelta(days=30 * (k - 1))).replace(day=1)
        firsts.append((today - m).days)
    offs = [o for o in offs if o not in firsts and o > 0] + firsts
    files = {}
    for i, o in enumerate(offs):
        name = random.choice(["db %s.tar.gz", "web-%s.tar.gz", "my backup %s final.tar.gz"]) % i
        p = os.path.join(d, name)
        open(p, "w").write("x")
        t = datetime.datetime.combine(today - datetime.timedelta(days=o), datetime.time(12, 0)).timestamp()
        os.utime(p, (t, t)); files[name] = t
    others = ["notes.txt", "keep me.tar", "x.tar.gz.bak", "sub/old.tar.gz", "sub dir/older one.tar.gz"]
    for o in others:
        p = os.path.join(d, o); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "w").write("o")
        os.utime(p, (1500000000, 1500000000))
    return base, d, files, others
def expected(files):
    order = sorted(files, key=lambda n: -files[n])
    keep = set(order[:7])
    for n in order:
        if datetime.datetime.fromtimestamp(files[n]).day == 1: keep.add(n)
    return keep
def state(d):
    out = set()
    for r, ds, fs in os.walk(d):
        for f in fs: out.add(os.path.relpath(os.path.join(r, f), d))
    return out
S = "/usr/local/bin/rotate-backups"
if mode in ("basic", "idem"):
    base, d, files, others = build()
    keep = expected(files)
    for _ in range(1 if mode == "basic" else 2):
        r = subprocess.run([S, d], capture_output=True)
        if r.returncode != 0: sys.exit("nonzero exit")
    want = keep | set(others)
    got = state(d)
    shutil.rmtree(base)
    if got != want: sys.exit("mismatch: missing=%s extra=%s" % (sorted(want - got), sorted(got - want)))
elif mode == "edge":
    r = subprocess.run([S, "/nonexistent/dir %d" % random.randint(1, 999)], capture_output=True)
    if r.returncode == 0: sys.exit("missing dir returned 0")
    base = tempfile.mkdtemp(prefix="rot empty ")
    r = subprocess.run([S, base], capture_output=True)
    shutil.rmtree(base)
    if r.returncode != 0: sys.exit("empty dir failed")
    base, d, files, others = build()
    r = subprocess.run([S, "daily backups"], cwd=base, capture_output=True)
    got = state(d); want = expected(files) | set(others); shutil.rmtree(base)
    if got != want: sys.exit("relative path run wrong")
PY
  need "keeps exactly the 7 newest + 1st-of-month files; leaves other files alone" python3 /tmp/rotcheck.py basic
  need "second run changes nothing (idempotent)" python3 /tmp/rotcheck.py idem
  need "missing dir -> non-zero, empty dir -> ok, relative path works" python3 /tmp/rotcheck.py edge
}
solve() {
  cat > /usr/local/bin/rotate-backups <<'S'
#!/bin/bash
dir=$1
[ -d "$dir" ] || { echo "usage: rotate-backups DIR" >&2; exit 1; }
i=0
while IFS= read -r -d '' rec; do
  secs=${rec%% *}; f=${rec#* }; secs=${secs%.*}; i=$((i+1))
  [ "$i" -le 7 ] && continue
  [ "$(date -d "@$secs" +%d)" = 01 ] && continue
  rm -- "$f"
done < <(find "$dir" -maxdepth 1 -type f -name '*.tar.gz' -printf '%T@ %p\0' | sort -z -rn)
exit 0
S
  chmod +x /usr/local/bin/rotate-backups
}
