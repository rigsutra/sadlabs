ID=fd08; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=15
TITLE="Archives: unpack a release and back up the logs"
DESC="Two jobs with tar.

Job 1: /home/admin/release.tar.gz is a new release. Extract it into /opt/release
(create the folder if needed; you need sudo to write under /opt).

Job 2: Create /home/admin/logs-backup.tar.gz containing the contents of /var/log/myapp,
but WITHOUT any files ending in .tmp.

Check: sadcheck

Commands that help:
  tar -tzf FILE.tar.gz            list what is inside an archive
  tar -xzf FILE.tar.gz -C DIR     extract into DIR
  tar -czf OUT.tar.gz DIR         create a gzip archive of DIR
  tar --exclude='*.tmp' ...       leave matching files out
  sudo mkdir -p DIR               create a directory as root"
HINTS=("Letters: c=create x=extract t=list z=gzip f=file. Put --exclude before the directory name.")
SOLUTION="sudo mkdir -p /opt/release && sudo tar -xzf ~/release.tar.gz -C /opt/release
tar -czf ~/logs-backup.tar.gz --exclude='*.tmp' -C /var/log myapp
Use 'tar -tzf' to inspect an archive before extracting it. -C changes directory first."
setup() {
  local v="v$((RANDOM%9+1)).$((RANDOM%20)).$((RANDOM%10))"
  local t; t=$(mktemp -d); mkdir -p "$t/app/bin"
  echo "$v" > "$t/app/VERSION"; echo "echo run" > "$t/app/bin/run.sh"
  tar -czf /home/admin/release.tar.gz -C "$t" app; rm -rf "$t"
  chown admin: /home/admin/release.tar.gz; rm -rf /opt/release /home/admin/logs-backup.tar.gz
  rm -rf /var/log/myapp; mkdir -p /var/log/myapp/old
  for f in app.log error.log old/app-1.log; do echo "log $RANDOM" > /var/log/myapp/$f; done
  for f in cache.tmp old/scratch.tmp; do echo junk > /var/log/myapp/$f; done
  echo "$v" > "$SAD/version"
}
check() {
  need "release extracted under /opt/release" bash -c 'f=$(find /opt/release -name VERSION | head -1); [ -n "$f" ] && [ "$(cat "$f")" = "$(cat '"$SAD"'/version)" ]'
  need "backup archive is a valid gzip tar" tar -tzf /home/admin/logs-backup.tar.gz
  need "backup has the .log files" bash -c 't=$(tar -tzf /home/admin/logs-backup.tar.gz); for f in app.log error.log old/app-1.log; do echo "$t" | grep -q "${f}$" || exit 1; done'
  need "backup has no .tmp files" bash -c '! tar -tzf /home/admin/logs-backup.tar.gz | grep -q "\.tmp$"'
}
solve() { mkdir -p /opt/release; tar -xzf release.tar.gz -C /opt/release; tar -czf logs-backup.tar.gz --exclude='*.tmp' -C /var/log myapp; }
