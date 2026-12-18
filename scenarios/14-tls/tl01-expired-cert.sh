ID=tl01; TOPIC=tls; LEVEL=easy; TYPE=fix; TIME=15
TITLE="The padlock turned red: expired certificate"
DESC="nginx serves https://localhost/ with a self-signed certificate that has expired.
Monitoring is screaming and browsers refuse the page.

Task: replace the certificate and key in /etc/nginx/ssl/ with a new self-signed
pair whose validity period is at least 365 days, starting now, with the
Subject Alternative Name DNS:localhost. nginx must serve the new certificate.

Check: sadcheck"
HINTS=("Look at the dates: openssl x509 -in /etc/nginx/ssl/site.crt -noout -dates -subject -ext subjectAltName"
       "openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost -keyout KEY -out CRT. Then reload nginx (nginx reads certificates only on start/reload).")
SOLUTION="openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost \\
  -addext subjectAltName=DNS:localhost -keyout /etc/nginx/ssl/site.key -out /etc/nginx/ssl/site.crt
chmod 600 /etc/nginx/ssl/site.key; nginx -t && systemctl reload nginx
Verify: echo | openssl s_client -connect localhost:443 2>/dev/null | openssl x509 -noout -dates"

bdcert() { # key subj san start end out  (self-signed with explicit, possibly past, dates)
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
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "<h1>Storefront $tag</h1>" > /var/www/html/index.html
  mkdir -p /etc/nginx/ssl
  openssl genrsa -out /etc/nginx/ssl/site.key 2048 2>/dev/null; chmod 600 /etc/nginx/ssl/site.key
  bdcert /etc/nginx/ssl/site.key /CN=localhost DNS:localhost \
    "$(date -u -d '-400 days' +%Y%m%d%H%M%SZ)" "$(date -u -d '-35 days' +%Y%m%d%H%M%SZ)" /etc/nginx/ssl/site.crt
  cat > /etc/nginx/sites-available/default <<'N'
server {
  listen 443 ssl default_server;
  server_name localhost;
  ssl_certificate /etc/nginx/ssl/site.crt;
  ssl_certificate_key /etc/nginx/ssl/site.key;
  root /var/www/html; index index.html;
}
N
  echo "$tag" > "$SAD/tag"
  systemctl enable --now nginx 2>/dev/null; sleep 1; true
}
check() {
  need "nginx is running" systemctl is-active --quiet nginx
  openssl s_client -connect 127.0.0.1:443 -servername localhost </dev/null 2>/dev/null | openssl x509 > /tmp/served.pem 2>/dev/null
  need "nginx serves a certificate" test -s /tmp/served.pem
  need "certificate is valid today and trusted for localhost (SAN)" bash -c 'curl -s --cacert /tmp/served.pem https://localhost/ | grep -q "$(cat /root/.sad/tag)"'
  need "SAN contains DNS:localhost" bash -c 'openssl x509 -in /tmp/served.pem -noout -ext subjectAltName | grep -q "DNS:localhost"'
  need "validity period is at least 365 days" bash -c '
    s=$(date -d "$(openssl x509 -in /tmp/served.pem -noout -startdate | cut -d= -f2)" +%s)
    e=$(date -d "$(openssl x509 -in /tmp/served.pem -noout -enddate | cut -d= -f2)" +%s)
    [ $((e-s)) -ge $((365*86400)) ]'
}
solve() {
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost \
    -keyout /etc/nginx/ssl/site.key -out /etc/nginx/ssl/site.crt 2>/dev/null
  chmod 600 /etc/nginx/ssl/site.key; nginx -t 2>/dev/null && systemctl reload nginx; sleep 1
}
