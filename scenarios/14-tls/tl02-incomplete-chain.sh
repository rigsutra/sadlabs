ID=tl02; TOPIC=tls; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Works in the browser, fails in curl: incomplete chain"
DESC="https://localhost/ is served with a certificate issued by an intermediate CA,
which was issued by a root CA. Clients that only trust the root
(/usr/local/share/ca/root.pem) cannot verify the site:

  curl --cacert /usr/local/share/ca/root.pem https://localhost/   # fails

The root file and the certificate files themselves are fine; do not replace them.
The intermediate certificate is /etc/nginx/ssl/intermediate.crt.

Task: fix the nginx setup so that the command above succeeds and
'openssl s_client' reports 'Verify return code: 0 (ok)' when given -CAfile root.pem.

Check: sadcheck"
HINTS=("A server must send its leaf certificate AND every intermediate (not the root). See: openssl s_client -connect localhost:443 -showcerts </dev/null | grep -c BEGIN"
       "ssl_certificate takes ONE file, but that file may contain several PEM certificates: leaf first, then the intermediate. cat leaf intermediate > fullchain.crt, point nginx at it, reload.")
SOLUTION="cat /etc/nginx/ssl/leaf.crt /etc/nginx/ssl/intermediate.crt > /etc/nginx/ssl/fullchain.crt
sed -i 's|ssl_certificate /etc/nginx/ssl/leaf.crt|ssl_certificate /etc/nginx/ssl/fullchain.crt|' /etc/nginx/sites-available/default
nginx -t && systemctl reload nginx"
setup() {
  local d=/etc/nginx/ssl tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "<h1>Chain $tag</h1>" > /var/www/html/index.html; echo "$tag" > "$SAD/tag"
  mkdir -p /usr/local/share/ca $d; local w; w=$(mktemp -d)
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=Lab Root CA" -keyout $w/root.key -out /usr/local/share/ca/root.pem \
    -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -subj "/CN=Lab Issuing CA" -keyout $w/int.key -out $w/int.csr 2>/dev/null
  printf 'basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n' > $w/int.ext
  openssl x509 -req -in $w/int.csr -CA /usr/local/share/ca/root.pem -CAkey $w/root.key -CAcreateserial -days 1800 -extfile $w/int.ext -out $d/intermediate.crt 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -subj "/CN=localhost" -keyout $d/leaf.key -out $w/leaf.csr 2>/dev/null
  printf 'subjectAltName=DNS:localhost\nbasicConstraints=CA:FALSE\n' > $w/leaf.ext
  openssl x509 -req -in $w/leaf.csr -CA $d/intermediate.crt -CAkey $w/int.key -CAcreateserial -days 365 -extfile $w/leaf.ext -out $d/leaf.crt 2>/dev/null
  chmod 600 $d/leaf.key; rm -rf $w
  sha256sum /usr/local/share/ca/root.pem > "$SAD/root.sha"
  cat > /etc/nginx/sites-available/default <<'N'
server {
  listen 443 ssl default_server;
  server_name localhost;
  ssl_certificate /etc/nginx/ssl/leaf.crt;
  ssl_certificate_key /etc/nginx/ssl/leaf.key;
  root /var/www/html; index index.html;
}
N
  systemctl enable --now nginx 2>/dev/null; sleep 1; true
}
check() {
  need "root.pem is unmodified" sha256sum -c --status /root/.sad/root.sha
  need "nginx is running" systemctl is-active --quiet nginx
  need "curl --cacert root.pem https://localhost/ works" bash -c 'curl -s --cacert /usr/local/share/ca/root.pem https://localhost/ | grep -q "$(cat /root/.sad/tag)"'
  need "server sends the intermediate too (2+ certificates)" bash -c '[ "$(openssl s_client -connect 127.0.0.1:443 -servername localhost -showcerts </dev/null 2>/dev/null | grep -c "BEGIN CERTIFICATE")" -ge 2 ]'
  need "openssl verifies the chain against root.pem" bash -c 'openssl s_client -connect 127.0.0.1:443 -servername localhost -CAfile /usr/local/share/ca/root.pem -verify_return_error </dev/null 2>&1 | grep -q "Verify return code: 0"'
}
solve() {
  cat /etc/nginx/ssl/leaf.crt /etc/nginx/ssl/intermediate.crt > /etc/nginx/ssl/fullchain.crt
  sed -i 's|ssl_certificate /etc/nginx/ssl/leaf.crt|ssl_certificate /etc/nginx/ssl/fullchain.crt|' /etc/nginx/sites-available/default
  nginx -t 2>/dev/null && systemctl reload nginx; sleep 1
}
