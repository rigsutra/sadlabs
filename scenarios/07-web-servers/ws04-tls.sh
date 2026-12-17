ID=ws04; TOPIC=web-servers; LEVEL=medium; TYPE=do; TIME=25
TITLE="Turn on HTTPS"
DESC="nginx serves the site in /var/www/html over plain HTTP. Security wants TLS.

Task:
  1. Create a self-signed certificate for CN 'shop.local' (key + cert under /etc/nginx/tls/)
  2. Serve the site over HTTPS on port 443 with that certificate
  3. Redirect all HTTP requests on port 80 to HTTPS with a 301
  4. Allow only TLSv1.2 and TLSv1.3

Check: sadcheck"
HINTS=("openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj '/CN=shop.local' -keyout KEY -out CRT"
       "Two server blocks: one 'listen 443 ssl' with ssl_certificate/ssl_certificate_key/ssl_protocols, one 'listen 80' with 'return 301 https://\$host\$request_uri;'")
SOLUTION="mkdir -p /etc/nginx/tls && openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=shop.local \\
  -keyout /etc/nginx/tls/shop.key -out /etc/nginx/tls/shop.crt && chmod 600 /etc/nginx/tls/shop.key
server { listen 80 default_server; return 301 https://\$host\$request_uri; }
server { listen 443 ssl default_server; ssl_certificate /etc/nginx/tls/shop.crt; ssl_certificate_key /etc/nginx/tls/shop.key;
         ssl_protocols TLSv1.2 TLSv1.3; root /var/www/html; index index.html; }
Verify: curl -vk https://localhost/  and  openssl s_client -connect localhost:443 -tls1_1 (must fail)."
setup() { echo '<h1>Secure shop</h1>' > /var/www/html/index.html; systemctl enable --now nginx 2>/dev/null; true; }
check() {
  need "https://localhost/ serves the site" bash -c 'curl -sk https://localhost/ | grep -q "Secure shop"'
  need "certificate CN is shop.local" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 -noout -subject | grep -q "CN *= *shop.local"'
  need "http redirects with 301 to https" bash -c 'curl -sI http://localhost/x | grep -q "^HTTP/1.1 301" && curl -sI http://localhost/x | grep -qi "^location: https://localhost/x"'
  need "TLSv1.1 refused" bash -c '! echo | openssl s_client -connect 127.0.0.1:443 -tls1_1 >/dev/null 2>&1'
  need "TLSv1.2 accepted" bash -c 'echo | openssl s_client -connect 127.0.0.1:443 -tls1_2 >/dev/null 2>&1'
}
solve() {
  mkdir -p /etc/nginx/tls
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=shop.local -keyout /etc/nginx/tls/shop.key -out /etc/nginx/tls/shop.crt 2>/dev/null
  chmod 600 /etc/nginx/tls/shop.key
  cat > /etc/nginx/sites-available/default <<'N'
server { listen 80 default_server; return 301 https://$host$request_uri; }
server {
  listen 443 ssl default_server;
  ssl_certificate /etc/nginx/tls/shop.crt; ssl_certificate_key /etc/nginx/tls/shop.key;
  ssl_protocols TLSv1.2 TLSv1.3;
  root /var/www/html; index index.html;
}
N
  nginx -t && systemctl reload nginx; sleep 0.5
}
