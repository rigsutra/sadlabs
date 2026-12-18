ID=tl05; TOPIC=tls; LEVEL=hard; TYPE=do; TIME=35
TITLE="Run your own CA for app.internal"
DESC="The internal app runs behind nginx on plain HTTP (port 80). /etc/hosts already
maps app.internal to 127.0.0.1. Policy: no more self-signed certificates that
everyone has to click through; build a tiny private CA instead.

Task:
  1. Create your own CA (a key and a self-signed CA certificate).
  2. Issue a certificate for app.internal signed by that CA (SAN DNS:app.internal).
  3. Serve the site over HTTPS on port 443 for app.internal with it.
  4. Make this system trust your CA, so that a plain
        curl https://app.internal/
     works, without -k and without --cacert.

Check: sadcheck"
HINTS=("Order: CA key -> CA cert (openssl req -x509 ... CA:TRUE) -> server key + CSR -> sign the CSR with the CA (openssl x509 -req -CA ... -extfile with subjectAltName) -> nginx.")
HINTS+=("Debian trusts CA certificates placed (as *.crt) in /usr/local/share/ca-certificates/; then run update-ca-certificates. The server certificate itself must NOT be the thing you trust: its issuer must differ from its subject.")
SOLUTION="w=/etc/nginx/ssl; mkdir -p \$w; cd \$w
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj '/CN=Internal Root CA' -addext basicConstraints=critical,CA:TRUE -keyout ca.key -out ca.crt
openssl req -newkey rsa:2048 -nodes -subj /CN=app.internal -keyout app.key -out app.csr
printf 'subjectAltName=DNS:app.internal\\n' > app.ext
openssl x509 -req -in app.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile app.ext -out app.crt
cp ca.crt /usr/local/share/ca-certificates/internal-ca.crt && update-ca-certificates
nginx server block: listen 443 ssl; server_name app.internal; ssl_certificate app.crt; ssl_certificate_key app.key; then reload."
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "<h1>Internal app $tag</h1>" > /var/www/html/index.html; echo "$tag" > "$SAD/tag"
  cp /etc/hosts /tmp/h.new; echo "127.0.0.1 app.internal" >> /tmp/h.new; cat /tmp/h.new > /etc/hosts; rm -f /tmp/h.new
  systemctl enable --now nginx 2>/dev/null; sleep 1; true
}
check() {
  need "nginx is running" systemctl is-active --quiet nginx
  need "plain 'curl https://app.internal/' works (system trusts the cert)" bash -c 'curl -s https://app.internal/ | grep -q "$(cat /root/.sad/tag)"'
  echo | openssl s_client -connect 127.0.0.1:443 -servername app.internal 2>/dev/null | openssl x509 > /tmp/served.pem 2>/dev/null
  need "certificate has SAN DNS:app.internal" bash -c 'openssl x509 -in /tmp/served.pem -noout -ext subjectAltName | grep -q "DNS:app.internal"'
  need "certificate was issued by a CA (issuer differs from subject)" bash -c '[ "$(openssl x509 -in /tmp/served.pem -noout -issuer | sed "s/^issuer=//")" != "$(openssl x509 -in /tmp/served.pem -noout -subject | sed "s/^subject=//")" ]'
}
solve() {
  local w=/etc/nginx/ssl; mkdir -p $w; cd $w
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj '/CN=Internal Root CA' -addext basicConstraints=critical,CA:TRUE -keyout ca.key -out ca.crt 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -subj /CN=app.internal -keyout app.key -out app.csr 2>/dev/null
  printf 'subjectAltName=DNS:app.internal\n' > app.ext
  openssl x509 -req -in app.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile app.ext -out app.crt 2>/dev/null
  cp ca.crt /usr/local/share/ca-certificates/internal-ca.crt; update-ca-certificates >/dev/null 2>&1
  cat > /etc/nginx/sites-available/default <<'N'
server { listen 80 default_server; root /var/www/html; index index.html; }
server { listen 443 ssl; server_name app.internal; ssl_certificate /etc/nginx/ssl/app.crt; ssl_certificate_key /etc/nginx/ssl/app.key; root /var/www/html; index index.html; }
N
  nginx -t 2>/dev/null && systemctl reload nginx; sleep 1
}
