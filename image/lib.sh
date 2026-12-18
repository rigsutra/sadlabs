# Helpers sourced by every scenario (setup + check run as root).
ANSWER=/home/admin/mysolution
SAD=/root/.sad

N_OK=0; N_BAD=0
ok()   { echo "  [PASS] $*"; N_OK=$((N_OK+1)); }
bad()  { echo "  [FAIL] $*"; FAILED=1; N_BAD=$((N_BAD+1)); }
# Section header for multi-milestone projects (capstones).
milestone() { echo; echo "  ── $* ──"; }
need() { # need "description" command...
  local d=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi
}
# Store an expected answer (root-only) during setup.
expect() { printf '%s\n' "$1" > "$SAD/expected"; chmod 600 "$SAD/expected"; }
# Compare /home/admin/mysolution to the stored answer (trim whitespace).
check_answer() {
  [ -f "$ANSWER" ] || { bad "$ANSWER does not exist"; return; }
  local got want
  got=$(sed 's/[[:space:]]*$//' "$ANSWER" | sed '/^$/d')
  want=$(sed 's/[[:space:]]*$//' "$SAD/expected" | sed '/^$/d')
  if [ "$got" = "$want" ]; then ok "answer is correct"; else bad "answer in $ANSWER is not correct"; fi
}
# Make a small ext4 filesystem from a file and mount it (for disk scenarios).
mkdisk() { # mkdisk /mountpoint sizeMB [extra mkfs args]
  local mp=$1 size=$2; shift 2
  local img="/var/lib/sad-$(echo "$mp" | tr / _).img"
  mkdir -p "$mp"
  dd if=/dev/zero of="$img" bs=1M count="$size" status=none
  mkfs.ext4 -q -F "$@" "$img"
  mount -o loop "$img" "$mp"
}
wait_port() { for _ in $(seq 1 50); do curl -s -o /dev/null "http://127.0.0.1:$1" && return 0; sleep 0.2; done; return 1; }
