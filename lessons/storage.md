# Disks, Filesystems & Storage

> Why it matters: "disk full" is the most common cause of production outages, and it comes in several disguises (blocks, inodes, hidden mounts, deleted-but-open files).

## Concepts

### Blocks and inodes
A filesystem has two finite resources: data blocks (space) and inodes (one per file or directory). Running out of either gives `No space left on device`.

```bash
df -h /srv/cache     # block usage
df -i /srv/cache     # inode usage
```
Millions of tiny files exhaust inodes while `df -h` looks fine. Find the directory with the most entries and remove the files, not the directory contents blindly.

```bash
for d in /srv/cache/*/; do echo "$(find "$d" | wc -l) $d"; done | sort -rn | head
```

### df vs du
`df` asks the filesystem how much is used. `du` adds up files it can see by walking directories. They disagree when:
- a deleted file is still held open by a process (space freed only when it closes);
- files sit underneath a mount point, hidden by a filesystem mounted on top of that directory;
- reserved blocks, snapshots, or sparse files are involved.

```bash
du -xh --max-depth=1 /data | sort -h | tail
lsof +L1                 # open files with link count 0
findmnt                  # who is mounted where
```
To see what a mount hides, look at the underlying directory via a bind mount of the parent: `mount --bind / /mnt/rootview` then `du /mnt/rootview/data`.

### Truncate, don't delete, a file in use
`rm` on a file a process holds open does not free space. Truncating it does: `: > file` or `truncate -s 0 file`. Or restart/signal the process so it reopens its files.

### Mounting and /etc/fstab
`/etc/fstab` lines have six fields: device, mount point, type, options, dump, pass. Use UUIDs (`blkid`) rather than device names. A bad entry can stop boot, so always test with `mount -a` and `findmnt --verify`.

```fstab
UUID=1234-abcd  /mnt/appdata  ext4  defaults,nofail  0  2
```
Loop devices let a file act as a disk: `mount -o loop disk.img /mnt/x`. The mount point directory must exist. `lsblk -f` lists devices, filesystems and UUIDs.

### File attributes
Beyond permissions, ext4 has attributes such as immutable (`i`) and append-only (`a`). An immutable file cannot be modified, renamed or deleted, even by root, until the flag is cleared.

```bash
lsattr /etc/app/app.conf
chattr -i /etc/app/app.conf
```
Whenever root gets `Operation not permitted` and the mode looks fine, check `lsattr`.

### Safe clean-up order
Find the biggest consumers first (`du -xh`, `ncdu`), prefer rotating/compressing logs, and never touch data directories. Confirm free space with `df` afterwards.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `df -h` / `df -i` | free space / inodes | `df -hT` |
| `du` | usage per directory | `du -xh --max-depth=1 /var \| sort -h` |
| `lsof +L1` | deleted-but-open files | `lsof +L1` |
| `findmnt` | mounts as a tree | `findmnt /mnt/appdata` |
| `lsblk` / `blkid` | devices and UUIDs | `lsblk -f` |
| `mount` / `umount` | attach/detach | `mount -a` |
| `lsattr` / `chattr` | file attributes | `chattr -i file` |
| `truncate` | empty a file in place | `truncate -s 0 big.log` |
| `find` | locate large/old files | `find /var -size +50M` |
| `ncdu` | interactive usage | `ncdu -x /` |

## Common failure patterns

- `No space left on device` but `df -h` has room → inodes exhausted → `df -i`, count files per directory.
- `df` full, `du` small → open deleted files or data hidden under a mount → `lsof +L1`, `findmnt`, bind-mount the parent.
- Deleted a big log, no space freed → process still holds it open → truncate, or have the process reopen it.
- Root cannot edit or delete a file → immutable/append-only attribute → `lsattr`.
- `mount -a` fails → wrong UUID, type, missing mount point or bad options → `blkid`, `findmnt --verify`, `dmesg`.
- Boot drops to emergency mode → bad fstab entry without `nofail` → fix fstab from rescue shell.
- Everything slow on one disk → I/O saturation → `iostat -x`, `iotop`.

## Troubleshooting method

1. Identify the full resource: `df -h` and `df -i` for the affected path.
2. Confirm which filesystem a path lives on with `findmnt -T <path>`.
3. Locate consumers with `du -x` and `find -size`.
4. If numbers disagree, check open deleted files and hidden mounts.
5. Free space in the least destructive way (compress, rotate, truncate), never data.
6. Verify with `df`, then fix the cause (rotation, quotas, monitoring) so it does not recur.

## Practice

- `st01` No space left on device — free space on a full volume safely
- `st03` Even root can't edit this file — find out why permissions are not the whole story
- `st02` Disk has space, but no new files can be created — look past block usage
- `st04` The data volume doesn't mount — repair an /etc/fstab entry
- `st05` df says full, du says empty — reconcile two disagreeing tools

## Going further

- [df(1)](https://man7.org/linux/man-pages/man1/df.1.html) and [du(1)](https://man7.org/linux/man-pages/man1/du.1.html)
- [fstab(5)](https://man7.org/linux/man-pages/man5/fstab.5.html)
- [mount(8)](https://man7.org/linux/man-pages/man8/mount.8.html)
- [chattr(1)](https://man7.org/linux/man-pages/man1/chattr.1.html)
- [inode(7)](https://man7.org/linux/man-pages/man7/inode.7.html)
- [Debian Reference: disk management](https://www.debian.org/doc/manuals/debian-reference/ch09.en.html)
