ID=fd02; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=10
TITLE="Find files: how many big logs are eating the disk?"
DESC="The disk is filling up and you suspect large log files under /var/app, which has
many subfolders. Only files whose name ends in .log count, and only if they are
larger than 1 MB. Some names contain spaces, and there are big files that are not logs.

Task: count the .log files LARGER than 1 MB anywhere under /var/app and write just
the number to /home/admin/mysolution.

Check: sadcheck

Commands that help:
  find DIR -name '*.log'   find files by name pattern (quote the pattern)
  find DIR -size +1M       find files bigger than 1 megabyte
  wc -l                    count lines of input
  ls -lhR DIR              look around with human-readable sizes"
HINTS=("find accepts several tests in a row (they are AND-ed): find /var/app -type f -name '*.log' -size +1M"
       "Pipe the result to 'wc -l' to count lines. Names with spaces are fine for find.")
SOLUTION="find walks a directory tree and filters by tests. '-name' matches the name (quote it so the
shell does not expand the *), '-size +1M' matches files bigger than 1 MiB, '-type f' limits to
regular files. Piping to 'wc -l' counts the results: find /var/app -type f -name '*.log' -size +1M | wc -l"
setup() {
  rm -rf /var/app; mkdir -p /var/app/{web,api/old,db,"batch jobs/2026"}
  local n=0 i dirs=(/var/app/web /var/app/api /var/app/api/old /var/app/db "/var/app/batch jobs/2026")
  for i in $(seq 1 14); do
    local d="${dirs[$((RANDOM%5))]}" name
    case $((RANDOM%4)) in
      0) name="svc $i.log"; truncate -s $((2000+RANDOM%3000))K "$d/$name"; n=$((n+1)) ;;
      1) name="svc$i.log";  truncate -s $((1500+RANDOM%3000))K "$d/$name"; n=$((n+1)) ;;
      2) name="small$i.log"; truncate -s $((10+RANDOM%500))K "$d/$name" ;;
      3) name="dump$i.txt"; truncate -s 3M "$d/$name" ;;
    esac
  done
  truncate -s 4M /var/app/db/data.log.gz
  [ "$n" -ge 3 ] || { truncate -s 2M /var/app/web/extra.log; n=$((n+1)); }
  expect "$n"
}
check() { check_answer; }
solve() { find /var/app -type f -name '*.log' -size +1M | wc -l > mysolution; }
