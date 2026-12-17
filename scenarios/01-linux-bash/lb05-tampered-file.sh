ID=lb05; TOPIC=linux-bash; LEVEL=easy; TYPE=do; TIME=10
TITLE="Release integrity: one file was tampered with"
DESC="/srv/release holds a software release and its checksum manifest SHA256SUMS.
Security says exactly one file was modified after the release was signed.

Task: write the path of the tampered file, exactly as it appears in SHA256SUMS,
to /home/admin/mysolution.

Check: sadcheck"
HINTS=("sha256sum has a mode that verifies a manifest: see 'man sha256sum' (-c).")
SOLUTION="cd /srv/release && sha256sum -c --quiet SHA256SUMS   # prints only the FAILED line"
setup() {
  mkdir -p /srv/release; cd /srv/release
  for d in bin lib share/doc etc; do mkdir -p $d; for i in $(seq 1 30); do head -c $((RANDOM%4000+50)) /dev/urandom | base64 > $d/file-$i.dat; done; done
  find . -type f | sed 's|^\./||' | sort | xargs sha256sum > /tmp/sums; mv /tmp/sums SHA256SUMS
  local victim; victim=$(find . -type f ! -name SHA256SUMS | sed 's|^\./||' | shuf -n1)
  echo "# injected" >> "$victim"; touch -r SHA256SUMS "$victim"
  expect "$victim"
}
check() { check_answer; }
solve() { (cd /srv/release && sha256sum -c --quiet SHA256SUMS 2>/dev/null | cut -d: -f1) > /home/admin/mysolution; }
