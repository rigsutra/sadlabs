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
  truncate -s "${size}M" "$img"    # sparse: the filesystem size is real, the backing file grows as used
  mkfs.ext4 -q -F "$@" "$img"
  mount -o loop "$img" "$mp"
}
wait_port() { for _ in $(seq 1 50); do curl -s -o /dev/null "http://127.0.0.1:$1" && return 0; sleep 0.2; done; return 1; }

# Docker inside the practice server: /var/lib/docker on its own ext4 disk (overlay2 needs it).
start_docker() {
  mountpoint -q /var/lib/docker || mkdisk /var/lib/docker 4096
  systemctl start docker
  for _ in $(seq 1 50); do docker info >/dev/null 2>&1 && return 0; sleep 0.2; done; return 1
}
# Build a tiny offline base image (busybox: sh, httpd, nc, wget, ...) as $1 (default sadlabs/busybox:latest).
busybox_image() {
  local tag=${1:-sadlabs/busybox:latest} d; d=$(mktemp -d)
  mkdir -p "$d/rootfs/bin" "$d/rootfs/tmp" "$d/rootfs/etc"
  cp /bin/busybox "$d/rootfs/bin/"
  for c in $(/bin/busybox --list); do [ "$c" = busybox ] || ln -sf busybox "$d/rootfs/bin/$c"; done
  echo 'root:x:0:0:root:/root:/bin/sh' > "$d/rootfs/etc/passwd"; echo 'nobody:x:65534:65534:nobody:/:/bin/sh' >> "$d/rootfs/etc/passwd"
  printf 'root:x:0:\nnogroup:x:65534:\n' > "$d/rootfs/etc/group"
  tar -C "$d/rootfs" -c . | docker import -c 'CMD ["/bin/sh"]' - "$tag" >/dev/null
  rm -rf "$d"
}
