ID=ws02; TOPIC=web-servers; LEVEL=easy; TYPE=fix; TIME=10
TITLE="403 Forbidden"
DESC="nginx is running, but http://localhost/ returns 403 Forbidden for the
marketing site in /var/www/promo.

Task: make http://localhost/ return 200 with the promo page ('Big Sale').
No world-writable files.

Check: sadcheck"
HINTS=("The nginx error log says why: tail /var/log/nginx/error.log"
       "nginx workers run as www-data. Can www-data traverse every directory and read the file? namei -l /var/www/promo/index.html")
SOLUTION="error.log: 'open() \"/var/www/promo/index.html\" failed (13: Permission denied)'.
/var/www/promo is 700 and index.html is 600, both owned by root. chmod 755 /var/www/promo;
chmod 644 /var/www/promo/index.html. Test as the worker user: sudo -u www-data cat /var/www/promo/index.html"
setup() {
  mkdir -p /var/www/promo; echo '<h1>Big Sale</h1>' > /var/www/promo/index.html
  chmod 700 /var/www/promo; chmod 600 /var/www/promo/index.html
  sed -i 's|root /var/www/html;|root /var/www/promo;|' /etc/nginx/sites-available/default
  systemctl enable --now nginx 2>/dev/null
}
check() {
  need "http://localhost/ returns 200" bash -c '[ "$(curl -s -o /dev/null -w %{http_code} localhost/)" = 200 ]'
  need "serves the promo page" bash -c 'curl -s localhost/ | grep -q "Big Sale"'
  need "nothing world-writable in /var/www/promo" bash -c '[ -z "$(find /var/www/promo -perm -o+w)" ]'
}
solve() { chmod 755 /var/www/promo; chmod 644 /var/www/promo/index.html; }
