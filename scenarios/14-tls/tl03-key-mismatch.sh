ID=tl03; TOPIC=tls; LEVEL=medium; TYPE=fix; TIME=20
TITLE="nginx won't start: the key doesn't match the certificate"
DESC="After a 'tidy up', nginx refuses to start. The certificate is
/etc/nginx/ssl/site.crt (it is the right one, keep it). Its private key is
somewhere in /etc/nginx/ssl/archive/, mixed with several other keys.

Task: find the key that belongs to the certificate, configure nginx to use it
and get nginx running and serving https://localhost/. Do not create a new
certificate.

Check: sadcheck"
HINTS=("systemctl status nginx / nginx -t show 'key values mismatch'. A certificate and its key share the same public key."
       "Compare public keys: openssl x509 -in CRT -noout -pubkey | sha256sum  versus  openssl pkey -in KEY -pubout | sha256sum. Loop over archive/*.pem.")
SOLUTION="c=\$(openssl x509 -in /etc/nginx/ssl/site.crt -noout -pubkey | sha256sum)
for k in /etc/nginx/ssl/archive/*.pem; do [ \"\$(openssl pkey -in \$k -pubout | sha256sum)\" = \"\$c\" ] && echo \$k; done
Set ssl_certificate_key to the matching file in /etc/nginx/sites-available/default, then: nginx -t && systemctl restart nginx"
setup() {
  local d=/etc/nginx/ssl tag n i pick; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "<h1>Keys $tag</h1>" > /var/www/html/index.html; echo "$tag" > "$SAD/tag"
  mkdir -p $d/archive; pick=$((RANDOM%6))
  for i in 0 1 2 3 4 5; do
    n=$d/archive/key-$((2019+i))-$(head -c 2 /dev/urandom | od -An -tx1 | tr -d ' \n').pem
    openssl genrsa -out $n 2048 2>/dev/null; chmod 600 $n
    [ $i = $pick ] && cp $n /tmp/rightkey
  done
  openssl req -x509 -new -key /tmp/rightkey -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost -out $d/site.crt 2>/dev/null
  rm -f /tmp/rightkey
  openssl x509 -in $d/site.crt -fingerprint -sha256 -noout > "$SAD/cert.fp"
  local wrong; wrong=$(ls $d/archive/*.pem | while read -r f; do
    [ "$(openssl pkey -in "$f" -pubout | sha256sum)" != "$(openssl x509 -in $d/site.crt -noout -pubkey | sha256sum)" ] && echo "$f"; done | head -1)
  cat > /etc/nginx/sites-available/default <<N
server {
  listen 443 ssl default_server;
  server_name localhost;
  ssl_certificate /etc/nginx/ssl/site.crt;
  ssl_certificate_key $wrong;
  root /var/www/html; index index.html;
}
N
  systemctl stop nginx 2>/dev/null; systemctl enable nginx 2>/dev/null; true
}
check() {
  need "nginx is running" systemctl is-active --quiet nginx
  need "https://localhost/ answers" bash -c 'curl -sk https://localhost/ | grep -q "$(cat /root/.sad/tag)"'
  need "nginx serves the original certificate" bash -c '[ "$(echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 -noout -fingerprint -sha256)" = "$(cat /root/.sad/cert.fp)" ]'
  need "the original certificate file is unchanged" bash -c '[ "$(openssl x509 -in /etc/nginx/ssl/site.crt -noout -fingerprint -sha256)" = "$(cat /root/.sad/cert.fp)" ]'
}
solve() {
  local c k; c=$(openssl x509 -in /etc/nginx/ssl/site.crt -noout -pubkey | sha256sum)
  for k in /etc/nginx/ssl/archive/*.pem; do
    [ "$(openssl pkey -in "$k" -pubout | sha256sum)" = "$c" ] && sed -i "s|ssl_certificate_key .*|ssl_certificate_key $k;|" /etc/nginx/sites-available/default
  done
  nginx -t 2>/dev/null && systemctl restart nginx; sleep 1
}
