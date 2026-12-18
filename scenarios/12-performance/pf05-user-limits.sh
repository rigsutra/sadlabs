ID=pf05; TOPIC=performance; LEVEL=medium; TYPE=fix; TIME=15
TITLE="Per-user limits: builder cannot fork or open files"
DESC="The CI user 'builder' complains about 'fork: retry: Resource temporarily
unavailable' and 'Too many open files' during builds. Someone tuned limits for
this user, but it clearly went wrong.

Task: make a fresh login for builder get at least 65536 open files and at
least 4096 processes:
  su - builder -c 'ulimit -n'    (>= 65536)
  su - builder -c 'ulimit -u'    (>= 4096)

Check: sadcheck"
HINTS=("Per-user limits for logins come from pam_limits: /etc/security/limits.conf and /etc/security/limits.d/*.conf. Read them all, in order."
       "Files are read in lexical order and later lines win. Both soft and hard limits matter ('-' sets both). Check: 'su - builder -c \"ulimit -Sn; ulimit -Hn\"'.")
SOLUTION="/etc/security/limits.d/ holds a restrictive file for builder (low soft/hard nofile and nproc).
Edit or replace it, for example:  builder  -  nofile  65536   and   builder  -  nproc  4096
(and remove/override any later file that sets lower values). New logins pick it up; no reboot needed."
setup() {
  id builder >/dev/null 2>&1 || useradd -m -s /bin/bash builder
  grep -qs '^session.*pam_limits.so' /etc/pam.d/su /etc/pam.d/su-l || echo 'session required pam_limits.so' >> /etc/pam.d/su-l
  cat > /etc/security/limits.d/20-builder.conf <<'L'
# CI tuning, 2023: keep builds from running away
builder    soft    nofile    1024
builder    hard    nofile    4096
builder    soft    nproc     64
builder    hard    nproc     128
L
}
check() {
  need "su - builder: open files >= 65536" bash -c '[ "$(su - builder -c "ulimit -n")" -ge 65536 ]'
  need "su - builder: processes >= 4096" bash -c '[ "$(su - builder -c "ulimit -u")" -ge 4096 ]'
}
solve() { printf 'builder - nofile 65536\nbuilder - nproc 4096\n' > /etc/security/limits.d/20-builder.conf; }
