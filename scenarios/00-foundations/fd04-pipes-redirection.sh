ID=fd04; TOPIC=foundations; LEVEL=easy; TYPE=do; TIME=15
TITLE="Pipes and redirection: build two small reports"
DESC="Two jobs, both about moving program output around.

Job 1: /home/admin/users.csv has a header line (id,username,role) and one line per
login event, so usernames repeat. Write the UNIQUE usernames, sorted alphabetically,
one per line, to /home/admin/usernames.txt. Do not include the header.

Job 2: /usr/local/bin/noisy-report prints normal output AND error messages. Run it
and save ONLY the error messages (stderr) to /home/admin/errors.txt. Normal output
must not be in that file.

Check: sadcheck

Commands that help:
  cut -d, -f2    take the 2nd comma-separated column
  tail -n +2     skip the first line
  sort           sort lines;  sort -u  sorts and removes duplicates
  cmd > file     send normal output (stdout) to a file
  cmd 2> file    send error output (stderr) to a file
  cmd1 | cmd2    feed the output of cmd1 into cmd2"
HINTS=("Build the pipeline one step at a time: tail -n +2 users.csv | cut -d, -f2 | sort -u")
SOLUTION="Every program has two output streams: stdout (1) and stderr (2). '>' redirects stdout, '2>'
redirects stderr, so: noisy-report 2> ~/errors.txt (stdout still shows on screen).
For the users: tail -n +2 users.csv | cut -d, -f2 | sort -u > ~/usernames.txt. A pipe '|' connects the
stdout of one command to the stdin of the next."
setup() {
  local names=(ana bob carl dina erik fay gus hana ivan june) i
  { echo "id,username,role"; for i in $(seq 1 40); do echo "$i,${names[$((RANDOM%10))]},$(shuf -n1 -e dev ops qa)"; done; } > /home/admin/users.csv
  tail -n +2 /home/admin/users.csv | cut -d, -f2 | sort -u > "$SAD/users.expected"
  local c=$RANDOM
  cat > /usr/local/bin/noisy-report <<R
#!/bin/bash
echo "report start"
echo "ERROR: disk /dev/sdb not responding (code $c)" >&2
echo "processed 120 rows"
echo "WARNING: 3 rows skipped" >&2
echo "report done"
R
  chmod 755 /usr/local/bin/noisy-report
  printf 'ERROR: disk /dev/sdb not responding (code %s)\nWARNING: 3 rows skipped\n' "$c" > "$SAD/err.expected"
  chown admin: /home/admin/users.csv; rm -f /home/admin/usernames.txt /home/admin/errors.txt
}
check() {
  need "usernames.txt is the sorted unique list" cmp -s /home/admin/usernames.txt "$SAD/users.expected"
  need "errors.txt has exactly the stderr output" cmp -s /home/admin/errors.txt "$SAD/err.expected"
}
solve() { tail -n +2 users.csv | cut -d, -f2 | sort -u > usernames.txt; noisy-report 2> errors.txt >/dev/null; }
