ID=cp02; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: build a git push-to-deploy pipeline with rollback"
DESC="The 'shop' team deploys by hand and breaks production weekly. Build them a tiny
CI/CD pipeline on this server, using only git, bash and systemd.

What exists:
  - bare repository /srv/git/shop.git (owned by admin), working clone ~/shop
  - shop.service serves the directory /srv/shop/current on http://localhost:8090
    (/srv/shop/current is a symlink to a directory under /srv/shop/releases/)
  - every commit contains run_tests.sh, which exits non-zero when the build is bad

Requirements (all are checked by pushing real commits as admin):
1. Build: on every push to 'main' of /srv/git/shop.git, export the pushed commit into
   /srv/shop/releases/<short-sha>/ and run ./run_tests.sh inside it
2. Deploy: if the tests pass, switch /srv/shop/current to the new release ATOMICALLY
   (it must always be a symlink, never missing), so http://localhost:8090/VERSION shows the new version
3. Gate: if the tests fail, production is untouched, the failed release directory is
   removed, and the push output contains the words DEPLOY ABORTED
4. Housekeeping: /srv/shop/releases keeps at most 3 directories, never removing the live one
5. Rollback: /usr/local/bin/shop-rollback (run as admin) switches production back to the
   release that was live before the current one, and prints its short sha
6. Audit log: each deployment appends '<ISO-8601 time> <short-sha> OK' or '... FAILED' to
   /var/log/shop-deploys.log

Check: sadcheck (takes ~20s: it pushes 5 commits)"
HINTS=("Server-side git hooks live in /srv/git/shop.git/hooks/. post-receive gets '<old> <new> <ref>' lines on stdin, and anything it prints shows up in the pusher's terminal."
       "Export a commit without a working tree: git archive <sha> | tar -x -C <dir>. Atomic switch: ln -sfn <dir> /srv/shop/current.tmp && mv -T /srv/shop/current.tmp /srv/shop/current"
       "For rollback you need history: have the hook append each successful sha to a file, then rollback picks the entry before the live one.")
SOLUTION="post-receive (chmod +x, owned by admin):
  while read old new ref; do [ \"\$ref\" = refs/heads/main ] || continue
    sha=\$(git rev-parse --short \$new); dir=/srv/shop/releases/\$sha
    mkdir -p \$dir; git archive \$new | tar -x -C \$dir
    if (cd \$dir && ./run_tests.sh); then
      ln -sfn \$dir /srv/shop/current.tmp && mv -T /srv/shop/current.tmp /srv/shop/current
      echo \$sha >> /srv/shop/history; echo \"\$(date -Is) \$sha OK\" >> /var/log/shop-deploys.log
      # prune: keep the 3 newest, never the live one
    else rm -rf \$dir; echo \"\$(date -Is) \$sha FAILED\" >> /var/log/shop-deploys.log; echo 'DEPLOY ABORTED'; fi
  done
'mv -T' is atomic (rename(2)); 'ln -sfn' alone briefly removes the link. A post-receive hook can't
reject a push. To block bad code from even landing, use pre-receive (or CI on a branch + protected main)."
setup() {
  sudo -u admin bash -c 'git config --global user.name Admin; git config --global user.email admin@example.com; git config --global init.defaultBranch main'
  local src=/tmp/shop-src; rm -rf $src; mkdir -p $src; cd $src
  git init -q -b main
  echo 1.0.0 > VERSION
  echo '<html><head><title>Shop</title></head><body>Shop</body></html>' > index.html
  cat > run_tests.sh <<'SH'
#!/bin/bash
# Build checks: VERSION must be semver and index.html must have a title.
grep -qE '^[0-9]+\.[0-9]+\.[0-9]+$' VERSION || { echo "TEST FAIL: bad VERSION"; exit 1; }
grep -q '<title>' index.html || { echo "TEST FAIL: index.html has no <title>"; exit 1; }
echo "tests passed"
SH
  chmod +x run_tests.sh
  git -c user.name=Dev -c user.email=dev@example.com add . ; git -c user.name=Dev -c user.email=dev@example.com commit -qm "shop 1.0.0"
  mkdir -p /srv/git /srv/shop/releases
  git clone -q --bare $src /srv/git/shop.git
  local sha; sha=$(git rev-parse --short HEAD)
  mkdir -p /srv/shop/releases/$sha; git archive HEAD | tar -x -C /srv/shop/releases/$sha
  ln -sfn /srv/shop/releases/$sha /srv/shop/current
  cd /; rm -rf $src
  chown -R admin: /srv/git/shop.git /srv/shop
  sudo -u admin git clone -q /srv/git/shop.git /home/admin/shop
  printf '[Unit]\nDescription=shop static site\n[Service]\nExecStart=/usr/bin/python3 -m http.server 8090 --bind 127.0.0.1 --directory /srv/shop/current\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/shop.service
  systemctl daemon-reload; systemctl enable --now shop 2>/dev/null; wait_port 8090
}
check() {
  local w=/tmp/sadcheck-shop out v ver
  served() { curl -s --max-time 3 http://127.0.0.1:8090/VERSION; }
  rm -rf $w; sudo -u admin git clone -q /srv/git/shop.git $w 2>/dev/null || { bad "cannot clone /srv/git/shop.git as admin"; return; }
  push() { # push <version> [break]
    sudo -u admin bash -c "cd $w && echo '$1' > VERSION && git commit -qam 'release $1' && git rev-parse --short HEAD > .sha && git push -q origin main 2>&1"
  }
  local v1="2.$RANDOM.1" v2="2.$RANDOM.2" v4="3.$RANDOM.4" v5="3.$RANDOM.5"

  milestone "1-2. Build & deploy"
  push "$v1" >/dev/null; local s1; s1=$(cat $w/.sha)
  need "release directory /srv/shop/releases/$s1 created" test -d /srv/shop/releases/$s1
  need "good push deploys (VERSION=$v1 served)" bash -c "[ \"\$(curl -s --max-time 3 http://127.0.0.1:8090/VERSION)\" = '$v1' ]"
  need "/srv/shop/current is a symlink to the release" bash -c "[ -L /srv/shop/current ] && [ \"\$(readlink -f /srv/shop/current)\" = /srv/shop/releases/$s1 ]"
  push "$v2" >/dev/null; local s2; s2=$(cat $w/.sha)
  need "second push deploys (VERSION=$v2 served)" bash -c "[ \"\$(curl -s --max-time 3 http://127.0.0.1:8090/VERSION)\" = '$v2' ]"

  milestone "3. Gate"
  out=$(push "not-a-version"); local s3; s3=$(cat $w/.sha)
  need "failing tests print DEPLOY ABORTED to the pusher" bash -c "grep -q 'DEPLOY ABORTED' <<< \"\$1\"" _ "$out"
  need "production untouched (still $v2)" bash -c "[ \"\$(curl -s --max-time 3 http://127.0.0.1:8090/VERSION)\" = '$v2' ]"
  need "failed release directory removed" test ! -e /srv/shop/releases/$s3
  sudo -u admin bash -c "cd $w && git revert -q --no-edit HEAD >/dev/null && git push -q origin main 2>&1" >/dev/null

  milestone "4. Housekeeping"
  push "$v4" >/dev/null; local s4; s4=$(cat $w/.sha)
  push "$v5" >/dev/null; local s5; s5=$(cat $w/.sha)
  need "latest push live ($v5)" bash -c "[ \"\$(curl -s --max-time 3 http://127.0.0.1:8090/VERSION)\" = '$v5' ]"
  need "at most 3 release directories" bash -c '[ $(find /srv/shop/releases -mindepth 1 -maxdepth 1 -type d | wc -l) -le 3 ]'
  need "live release kept" test -d /srv/shop/releases/$s5

  milestone "5. Rollback"
  out=$(sudo -u admin timeout 10 /usr/local/bin/shop-rollback 2>&1)
  need "shop-rollback brings back the previous release ($v4)" bash -c "[ \"\$(curl -s --max-time 3 http://127.0.0.1:8090/VERSION)\" = '$v4' ]"
  need "shop-rollback prints the short sha" bash -c "grep -q '$s4' <<< \"\$1\"" _ "$out"
  need "current is still a symlink after rollback" test -L /srv/shop/current

  milestone "6. Audit log"
  need "OK lines logged" bash -c "grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[^ ]+ $s1 OK\$' /var/log/shop-deploys.log"
  need "FAILED line logged" bash -c "grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[^ ]+ $s3 FAILED\$' /var/log/shop-deploys.log"
  rm -rf $w
}
solve() {
  touch /var/log/shop-deploys.log; chown admin: /var/log/shop-deploys.log
  cat > /srv/git/shop.git/hooks/post-receive <<'SH'
#!/bin/bash
set -u
REL=/srv/shop/releases LOG=/var/log/shop-deploys.log
while read -r old new ref; do
  [ "$ref" = refs/heads/main ] || continue
  sha=$(git rev-parse --short "$new"); dir=$REL/$sha
  rm -rf "$dir"; mkdir -p "$dir"
  git archive "$new" | tar -x -C "$dir"
  if (cd "$dir" && ./run_tests.sh); then
    ln -sfn "$dir" /srv/shop/current.tmp && mv -T /srv/shop/current.tmp /srv/shop/current
    echo "$sha" >> /srv/shop/history
    echo "$(date -Is) $sha OK" >> "$LOG"; echo "Deployed $sha"
    live=$(readlink -f /srv/shop/current)
    ls -1dt "$REL"/*/ | tail -n +4 | while read -r d; do
      [ "$(readlink -f "$d")" = "$live" ] || rm -rf "$d"
    done
  else
    rm -rf "$dir"; echo "$(date -Is) $sha FAILED" >> "$LOG"
    echo "DEPLOY ABORTED: tests failed for $sha"
  fi
done
SH
  cat > /usr/local/bin/shop-rollback <<'SH'
#!/bin/bash
set -eu
live=$(basename "$(readlink -f /srv/shop/current)")
prev=$(grep -vx "$live" /srv/shop/history | while read -r s; do [ -d "/srv/shop/releases/$s" ] && echo "$s"; done | tail -1)
[ -n "$prev" ] || { echo "no previous release" >&2; exit 1; }
ln -sfn "/srv/shop/releases/$prev" /srv/shop/current.tmp && mv -T /srv/shop/current.tmp /srv/shop/current
echo "$prev"
SH
  chmod 755 /srv/git/shop.git/hooks/post-receive /usr/local/bin/shop-rollback
  chown admin: /srv/git/shop.git/hooks/post-receive
}
