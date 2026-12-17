ID=ws05; TOPIC=web-servers; LEVEL=medium; TYPE=fix; TIME=15
TITLE="413 Request Entity Too Large"
DESC="Users upload reports through http://localhost/upload (nginx proxies to an
upload backend on port 9002). Small files work; anything over 1 MB fails with
'413 Request Entity Too Large'.

Task: allow uploads up to 20 MB through nginx (a 15 MB upload must succeed),
and keep the backend timeouts so slow uploads don't get a 504.

Check: sadcheck"
HINTS=("Who sends the 413, nginx or the backend? Look at the Server header and the nginx error log."
       "nginx's default client_max_body_size is 1m. It can be set in http, server or location context.")
SOLUTION="Add 'client_max_body_size 20m;' to the server (or location /upload) block, then nginx -t &&
systemctl reload nginx. error.log says 'client intended to send too large body'."
setup() {
  mkdir -p /opt/upload
  cat > /opt/upload/up.py <<'PY'
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n=int(self.headers.get("Content-Length",0)); left=n
        while left>0: left-=len(self.rfile.read(min(65536,left)))
        self.send_response(200); self.end_headers(); self.wfile.write(f"stored {n} bytes\n".encode())
HTTPServer(("127.0.0.1", 9002), H).serve_forever()
PY
  systemd-run --unit=upload-backend python3 /opt/upload/up.py >/dev/null
  cat > /etc/nginx/sites-available/default <<'N'
server {
    listen 80 default_server;
    root /var/www/html;
    location /upload { proxy_pass http://127.0.0.1:9002; proxy_read_timeout 120s; }
}
N
  systemctl enable --now nginx 2>/dev/null; sleep 0.5
}
check() {
  head -c 15M /dev/urandom > /tmp/big.bin
  need "15 MB upload succeeds" bash -c 'curl -s --data-binary @/tmp/big.bin localhost/upload | grep -q "stored 15728640 bytes"'
  need "proxy_read_timeout kept" bash -c 'nginx -T 2>/dev/null | grep -q "proxy_read_timeout 120s"'
  rm -f /tmp/big.bin
}
solve() { sed -i 's|    root /var/www/html;|    root /var/www/html;\n    client_max_body_size 20m;|' /etc/nginx/sites-available/default; nginx -t && systemctl reload nginx; sleep 0.5; }
