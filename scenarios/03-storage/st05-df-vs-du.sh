ID=st05; TOPIC=storage; LEVEL=hard; TYPE=fix; TIME=25
TITLE="df says full, du says empty"
DESC="The /data volume is almost full according to 'df', but 'du -sh /data' finds
only a few MB. Nothing has a deleted file open (we checked lsof).

Task: free space so /data has at least 60 MB available. /data/reports must stay
mounted afterwards, and you must not delete anything in /data/current.

Check: sadcheck"
HINTS=("If no deleted-but-open file is the cause, something is hiding the files from du. Run 'findmnt' or 'mount'."
       "A filesystem mounted on a directory hides whatever was in that directory before.")
SOLUTION="Something wrote files into /data/reports BEFORE a second volume was mounted on top of it.
Those files are hidden but still use space. Either unmount, clean up, remount:
  umount /data/reports; rm /data/reports/*.bin; mount -a   (or mount the image again)
or, without unmounting: mount --bind /data /mnt/peek; rm /mnt/peek/reports/*.bin; umount /mnt/peek"
setup() {
  mkdisk /data 128
  mkdir -p /data/current /data/reports
  dd if=/dev/urandom of=/data/current/live.db bs=1M count=4 status=none
  md5sum /data/current/live.db > /root/.sad/db.md5
  dd if=/dev/zero of=/data/reports/export-2024.bin bs=1M count=50 status=none
  dd if=/dev/zero of=/data/reports/export-2025.bin bs=1M count=40 status=none
  mkdisk /data/reports 16
  echo '/var/lib/sad-_data_reports.img /data/reports ext4 loop 0 0' >> /etc/fstab
  echo "monthly report" > /data/reports/README
}
check() {
  need "/data/current untouched" md5sum -c --quiet /root/.sad/db.md5
  need "/data/reports still mounted" mountpoint -q /data/reports
  need "at least 60 MB free on /data" bash -c '[ $(df -BM --output=avail /data | tail -1 | tr -dc 0-9) -ge 60 ]'
}
solve() { mkdir -p /mnt/peek; mount --bind /data /mnt/peek; rm -f /mnt/peek/reports/*.bin; umount /mnt/peek; }
