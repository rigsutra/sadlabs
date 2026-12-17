ID=st04; TOPIC=storage; LEVEL=medium; TYPE=fix; TIME=15
TITLE="The data volume doesn't mount"
DESC="The data volume is the disk image /srv/disk.img (ext4). It should be mounted
at /mnt/appdata at boot via /etc/fstab, but 'mount -a' fails.

Task: fix /etc/fstab so that 'mount -a' mounts it at /mnt/appdata. Then write
the contents of /mnt/appdata/token.txt to /home/admin/mysolution.

Check: sadcheck (it unmounts and runs 'mount -a' itself)"
HINTS=("Run 'mount -a -v' and read the error carefully. Compare the line with 'man fstab'."
       "Check the file path, the mount point, the filesystem type ('blkid /srv/disk.img'), and spelling of options.")
SOLUTION="The fstab line has 4 mistakes: wrong image path, wrong mountpoint, wrong fs type, and the
'defualts' typo. Correct line:
  /srv/disk.img  /mnt/appdata  ext4  loop,defaults  0  0
Test fstab changes with 'mount -a' (or 'findmnt --verify') BEFORE rebooting a real server."
setup() {
  dd if=/dev/zero of=/srv/disk.img bs=1M count=20 status=none; mkfs.ext4 -q -F /srv/disk.img
  mkdir -p /mnt/appdata /tmp/m; mount -o loop /srv/disk.img /tmp/m
  head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n' > /tmp/m/token.txt; cp /tmp/m/token.txt /root/.sad/expected
  umount /tmp/m
  echo '/srv/disk.image  /mnt/app-data  ext3  loop,defualts  0  0' >> /etc/fstab
}
check() {
  umount /mnt/appdata 2>/dev/null
  need "'mount -a' succeeds" mount -a
  need "/mnt/appdata is mounted from /srv/disk.img" bash -c 'mountpoint -q /mnt/appdata && losetup -j /srv/disk.img | grep -q .'
  check_answer
}
solve() { sed -i '\|disk.image|d' /etc/fstab; echo '/srv/disk.img /mnt/appdata ext4 loop,defaults 0 0' >> /etc/fstab; mount -a; cat /mnt/appdata/token.txt > /home/admin/mysolution; }
