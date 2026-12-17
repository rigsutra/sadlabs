ID=ws01; TOPIC=web-servers; LEVEL=medium; TYPE=fix; TIME=20
TITLE="nginx won't start after the migration"
DESC="We migrated the shop from an old server to nginx. nginx refuses to start.

Task: get nginx running and serving the shop at http://localhost/ (the page
contains 'Welcome to the shop'). nginx must start on boot, and whatever got in
its way must not come back after a reboot.

Check: sadcheck"
HINTS=("Always start with 'nginx -t'. It tests the config and points to the file and line."
       "After the config is fixed: 'ss -ltnp sport = :80'. Who else wants port 80, and is it enabled?")
SOLUTION="1) nginx -t: missing ';' in /etc/nginx/sites-available/shop. Fix the line.
2) Port 80 is taken by legacy-web.service (a python http.server). systemctl disable --now legacy-web.
3) systemctl enable --now nginx.
The default site was also removed so 'shop' is the default_server."
setup() {
  mkdir -p /var/www/shop; echo '<h1>Welcome to the shop</h1>' > /var/www/shop/index.html
  rm -f /etc/nginx/sites-enabled/default
  cat > /etc/nginx/sites-available/shop <<'N'
server {
    listen 80 default_server;
    server_name _;
    root /var/www/shop
    index index.html;
    location / { try_files $uri $uri/ =404; }
}
N
  ln -s /etc/nginx/sites-available/shop /etc/nginx/sites-enabled/shop
  mkdir -p /srv/old; echo old > /srv/old/index.html
  printf '[Unit]\nDescription=Legacy web\n[Service]\nExecStart=/usr/bin/python3 -m http.server 80 --directory /srv/old\n[Install]\nWantedBy=multi-user.target\n' > /etc/systemd/system/legacy-web.service
  systemctl daemon-reload; systemctl enable --now legacy-web 2>/dev/null; systemctl start nginx 2>/dev/null; true
}
check() {
  need "nginx config valid" nginx -t
  need "nginx active" systemctl is-active nginx
  need "nginx enabled" systemctl is-enabled nginx
  need "legacy-web won't start on boot" bash -c '! systemctl is-enabled legacy-web'
  need "http://localhost/ shows the shop" bash -c 'curl -s localhost/ | grep -q "Welcome to the shop"'
}
solve() { sed -i 's|root /var/www/shop$|root /var/www/shop;|' /etc/nginx/sites-available/shop; systemctl disable --now legacy-web; systemctl enable --now nginx; sleep 0.5; }
