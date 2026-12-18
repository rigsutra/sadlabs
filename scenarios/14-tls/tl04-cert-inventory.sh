ID=tl04; TOPIC=tls; LEVEL=easy; TYPE=do; TIME=15
TITLE="Certificate inventory: what expires first?"
DESC="/srv/certs holds a dozen PEM certificates collected from various services.
File names are written by humans and cannot be trusted.

Task: among the certificates that are valid right now (already started, not
yet expired), find the one that expires FIRST. Write its file name (just the
name, e.g. foo.pem) to /home/admin/mysolution.

Check: sadcheck"
HINTS=("openssl x509 -in FILE -noout -subject -startdate -enddate  (use -checkend 0 to test expiry)"
       "Loop over /srv/certs/*.pem printing enddate; remember to ignore any certificate whose notBefore is still in the future. date -d converts the dates to sortable epoch seconds.")
SOLUTION="for f in /srv/certs/*.pem; do echo \"\$(date -d \"\$(openssl x509 -in \$f -noout -enddate | cut -d= -f2)\" +%s) \$(basename \$f) \$(openssl x509 -in \$f -noout -startdate | cut -d= -f2)\"; done | sort -n
Take the first line whose notBefore is not in the future."

bdcert() { # key subj san start end out
  local d; d=$(mktemp -d); : > "$d/idx"; echo 01 > "$d/ser"; mkdir "$d/new"
  cat > "$d/c.cnf" <<C
[ca]
default_ca=CA
[CA]
database=$d/idx
serial=$d/ser
new_certs_dir=$d/new
default_md=sha256
policy=pol
unique_subject=no
[pol]
commonName=supplied
[ext]
subjectAltName=$3
basicConstraints=CA:FALSE
C
  openssl req -new -key "$1" -subj "$2" -out "$d/r.csr"
  openssl ca -batch -config "$d/c.cnf" -selfsign -keyfile "$1" -in "$d/r.csr" -out "$6" -notext \
    -startdate "$4" -enddate "$5" -extensions ext >/dev/null 2>&1
  rm -rf "$d"
}
setup() {
  mkdir -p /srv/certs; local k=/tmp/k.pem i name nb na first
  openssl ecparam -genkey -name prime256v1 -noout -out $k 2>/dev/null
  local names=(gateway billing-api mail-relay vpn-edge metrics wiki ldap-proxy cdn-origin sso payments); local shuf
  shuf=$(printf '%s\n' "${names[@]}" | sort -R)
  set -- $shuf
  # unique expiries: winner in 20-60 days, others in 80-700 days (distinct)
  local win=$(( 20 + RANDOM % 41 )) others=() d
  while [ ${#others[@]} -lt 9 ]; do d=$(( 80 + RANDOM % 620 )); case " ${others[*]} " in *" $d "*) ;; *) others+=($d);; esac; done
  local f=$(date -u -d "+$win days" +%Y%m%d%H%M%SZ)
  name=$1; shift
  bdcert $k "/CN=$name.corp.example" "DNS:$name.corp.example" "$(date -u -d "-$(( 30 + RANDOM % 200 )) days" +%Y%m%d%H%M%SZ)" "$f" /srv/certs/$name.pem
  echo "$name.pem" > "$SAD/expected"; chmod 600 "$SAD/expected"
  i=0
  for name in "$@"; do
    bdcert $k "/CN=$name.corp.example" "DNS:$name.corp.example" "$(date -u -d "-$(( 30 + RANDOM % 200 )) days" +%Y%m%d%H%M%SZ)" "$(date -u -d "+${others[$i]} days" +%Y%m%d%H%M%SZ)" /srv/certs/$name.pem
    i=$((i+1))
  done
  # decoy 1: not yet valid, ends even earlier than the winner
  bdcert $k /CN=staging.corp.example DNS:staging.corp.example "$(date -u -d '+5 days' +%Y%m%d%H%M%SZ)" "$(date -u -d '+12 days' +%Y%m%d%H%M%SZ)" /srv/certs/staging-new.pem
  # decoy 2: misleading name, far expiry
  bdcert $k /CN=old.corp.example DNS:old.corp.example "$(date -u -d '-100 days' +%Y%m%d%H%M%SZ)" "$(date -u -d '+900 days' +%Y%m%d%H%M%SZ)" /srv/certs/expires-tomorrow.pem
  rm -f $k; chown -R admin: /srv/certs
}
check() { check_answer; }
solve() {
  local now; now=$(date +%s)
  for f in /srv/certs/*.pem; do
    s=$(date -d "$(openssl x509 -in "$f" -noout -startdate | cut -d= -f2)" +%s)
    e=$(date -d "$(openssl x509 -in "$f" -noout -enddate | cut -d= -f2)" +%s)
    [ "$s" -le "$now" ] && [ "$e" -gt "$now" ] && echo "$e $(basename "$f")"
  done | sort -n | head -1 | cut -d' ' -f2 > /home/admin/mysolution
}
