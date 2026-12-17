ID=lb06; TOPIC=linux-bash; LEVEL=easy; TYPE=fix; TIME=10
TITLE="bad interpreter: No such file or directory"
DESC="A colleague wrote /opt/report/run.sh on their laptop and copied it to the
server. Running it fails with a confusing error, but /bin/bash clearly exists.

Task: make '/opt/report/run.sh' run successfully as the admin user. Keep the
script's logic intact (it must still generate the report itself).

Check: sadcheck"
HINTS=("Look at the raw bytes: 'cat -A /opt/report/run.sh' or 'file /opt/report/run.sh'."
       "^M is a carriage return: Windows line endings (CRLF).")
SOLUTION="The file has CRLF line endings, so the kernel looks for '/bin/bash\\r'.
Fix with: sed -i 's/\\r\$//' /opt/report/run.sh   (or dos2unix)."
setup() {
  mkdir -p /opt/report
  printf '#!/bin/bash\r\n# generate_report: daily disk report\r\nout=/tmp/report.txt\r\necho "report ok $(hostname)" > "$out"\r\ndf -h / >> "$out"\r\ncat "$out"\r\n' > /opt/report/run.sh
  chmod 755 /opt/report/run.sh
}
check() {
  need "script runs as admin" sudo -u admin /opt/report/run.sh
  need "script still generates the report" grep -q generate_report /opt/report/run.sh
  need "report produced" grep -q "report ok" /tmp/report.txt
}
solve() { sed -i 's/\r$//' /opt/report/run.sh; }
