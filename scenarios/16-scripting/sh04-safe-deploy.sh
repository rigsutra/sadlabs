ID=sh04; TOPIC=scripting; LEVEL=medium; TYPE=fix; TIME=25
TITLE="Make the deploy script safe"
DESC="/opt/deploy/deploy.sh SRC DEST stages a copy of SRC in a temp directory,
runs SRC's build.sh there, then copies the result to DEST.
It is fragile: it keeps going after failed steps (and still 'deploys' a broken
build), leaves /tmp/deploy.* directories behind, and breaks on paths with spaces.

Task: fix the script so that
  - paths with spaces work for both SRC and DEST
  - any failing step aborts the script with a non-zero exit code and DEST is
    not touched when the build fails or SRC does not exist
  - the temp directory is ALWAYS removed, on success and on failure
  - on success it still prints 'deployed' and exits 0

Check: sadcheck (runs success and failure scenarios)"
HINTS=("Start with 'set -euo pipefail' and quote every variable. Use mktemp -d instead of a guessable name.")
SOLUTION="set -euo pipefail; TMP=\$(mktemp -d /tmp/deploy.XXXXXX); trap 'rm -rf \"\$TMP\"' EXIT;
quote \"\$SRC\", \"\$DEST\", \"\$TMP\"; cp -r \"\$SRC\"/. \"\$TMP/stage\"; copy to DEST only after build.sh succeeded.
The EXIT trap runs on success, on failure and on set -e aborts."
setup() {
  mkdir -p /opt/deploy
  cat > /opt/deploy/deploy.sh <<'SH'
#!/bin/bash
SRC=$1
DEST=$2
TMP=/tmp/deploy.$$
mkdir $TMP
mkdir $TMP/stage
cp -r $SRC/. $TMP/stage
cd $TMP/stage
bash ./build.sh
mkdir -p $DEST
cp -r $TMP/stage/. $DEST/
echo "deployed $SRC -> $DEST"
rm -rf $TMP
SH
  chmod 755 /opt/deploy/deploy.sh
}
check() {
  local D=/opt/deploy/deploy.sh t
  [ -x $D ] || { bad "$D is missing or not executable"; return; }
  t=$(mktemp -d); rm -rf /tmp/deploy.*
  mkdir -p "$t/rel v1" "$t/bad rel"
  echo hello > "$t/rel v1/app.txt"; printf '#!/bin/bash\ntouch built.flag\n' > "$t/rel v1/build.sh"
  echo hello > "$t/bad rel/app.txt"; printf '#!/bin/bash\nexit 1\n' > "$t/bad rel/build.sh"
  local out rc
  out=$(timeout 10 $D "$t/rel v1" "$t/out dir/live" 2>/dev/null); rc=$?
  if [ $rc -eq 0 ] && [ "$out" = "deployed $t/rel v1 -> $t/out dir/live" ] && [ -f "$t/out dir/live/app.txt" ] && [ -f "$t/out dir/live/built.flag" ]; then ok "success case: paths with spaces, built output deployed"
  else bad "success case failed (exit $rc, output: $out)"; fi
  ls -d /tmp/deploy.* >/dev/null 2>&1 && bad "temp directory left behind after success" || ok "no temp directory left after success"
  timeout 10 $D "$t/bad rel" "$t/out2" >/dev/null 2>&1; rc=$?
  [ $rc -ne 0 ] && ok "failed build gives a non-zero exit code" || bad "failed build still exits 0"
  [ ! -e "$t/out2/app.txt" ] && ok "DEST untouched when the build fails" || bad "a broken build was deployed to DEST"
  ls -d /tmp/deploy.* >/dev/null 2>&1 && bad "temp directory left behind after a failed build" || ok "no temp directory left after failure"
  timeout 10 $D "$t/does not exist" "$t/out3" >/dev/null 2>&1; rc=$?
  [ $rc -ne 0 ] && [ ! -e "$t/out3/app.txt" ] && ok "missing SRC aborts with non-zero exit" || bad "missing SRC should abort with non-zero exit"
  ls -d /tmp/deploy.* >/dev/null 2>&1 && bad "temp directory left behind after missing SRC" || ok "no temp directory left after missing SRC"
  rm -rf "$t"
}
solve() {
  cat > /opt/deploy/deploy.sh <<'SH'
#!/bin/bash
set -euo pipefail
SRC=$1
DEST=$2
TMP=$(mktemp -d /tmp/deploy.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/stage"
cp -r "$SRC"/. "$TMP/stage"
cd "$TMP/stage"
bash ./build.sh
mkdir -p "$DEST"
cp -r "$TMP/stage"/. "$DEST"/
echo "deployed $SRC -> $DEST"
SH
}
