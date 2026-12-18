ID=ha04; TOPIC=load-balancing; LEVEL=medium; TYPE=do; TIME=30
TITLE="Terminate TLS at the balancer"
DESC="HAProxy serves plain HTTP on :80 in front of two backends (127.0.0.1:9101-9102).
Backends speak HTTP only; they expose /headers, which echoes the X-Forwarded-* headers they receive.

Task:
  1. HAProxy terminates HTTPS on :443 with a certificate valid for the name 'localhost'
     (subjectAltName, not just CN). Keep the key private (root only)
  2. Plain HTTP on :80 answers 301 redirecting to the same path on https
  3. Backends must see X-Forwarded-For (client address) and X-Forwarded-Proto: https

Check: sadcheck"
HINTS=("HAProxy wants one PEM file: certificate followed by private key (cat crt key > site.pem). 'bind *:443 ssl crt /path/site.pem'."
       "openssl req -x509 ... -addext subjectAltName=DNS:localhost. Then 'option forwardfor', 'http-request set-header X-Forwarded-Proto https if { ssl_fc }' and 'http-request redirect scheme https code 301 unless { ssl_fc }'.")
SOLUTION="mkdir -p /etc/haproxy/certs && openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost \\
  -keyout /tmp/k -out /tmp/c && cat /tmp/c /tmp/k > /etc/haproxy/certs/site.pem && chmod 600 /etc/haproxy/certs/site.pem
frontend: bind *:80 / bind *:443 ssl crt /etc/haproxy/certs/site.pem / option forwardfor /
http-request set-header X-Forwarded-Proto https if { ssl_fc } / http-request redirect scheme https code 301 unless { ssl_fc }.
haproxy -c, systemctl reload haproxy. Test: curl --cacert <cert> https://localhost/headers"
# mkbackends NAME:PORT ... : tiny python backends (units lb-NAME) that answer with their own name
mkbackends() {
  mkdir -p /opt/lb /run/lb
  cat > /opt/lb/backend.py <<'PY'
import os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
NAME, PORT = sys.argv[1], int(sys.argv[2])
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        broken = os.path.exists("/run/lb/%s.broken" % NAME)
        if self.path.startswith("/headers"):
            b = "".join("%s: %s\n" % (k, v) for k, v in self.headers.items() if k.lower().startswith("x-forwarded")).encode()
            code = 200
        elif broken:
            b, code = b"error\n", 500
        elif self.path.startswith("/health"):
            b, code = b"ok\n", 200
        else:
            b, code = (NAME + "\n").encode(), 200
        self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *a): pass
ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
PY
  local s n p
  for s in "$@"; do
    n=${s%%:*}; p=${s##*:}
    printf '[Unit]\nDescription=Backend %s\n[Service]\nExecStart=/usr/bin/python3 /opt/lb/backend.py %s %s\nRestart=always\n[Install]\nWantedBy=multi-user.target\n' "$n" "$n" "$p" > /etc/systemd/system/lb-$n.service
  done
  systemctl daemon-reload
  for s in "$@"; do systemctl enable --now lb-${s%%:*} 2>/dev/null; wait_port ${s##*:}; done
}
# spread N : count of answers per backend name from N fresh requests to URL (default http://127.0.0.1/)
spread() { local n=$1 u=${2:-http://127.0.0.1/} i; for i in $(seq 1 "$n"); do curl -s -m 3 "$u" || echo FAIL; done | sort | uniq -c; }
cnt() { awk -v k="$1" '$2==k{print $1; f=1} END{if(!f)print 0}'; }
setup() {
  mkbackends app1:9101 app2:9102
  cat > /etc/haproxy/haproxy.cfg <<'H'
global
    log /dev/log local0
defaults
    mode http
    timeout connect 3s
    timeout client 30s
    timeout server 30s
frontend web
    bind *:80
    default_backend apps
backend apps
    balance roundrobin
    server app1 127.0.0.1:9101 check
    server app2 127.0.0.1:9102 check
H
  systemctl enable --now haproxy 2>/dev/null; sleep 1
}
check() {
  local crt; crt=$(mktemp)
  echo | openssl s_client -connect 127.0.0.1:443 2>/dev/null | openssl x509 > "$crt" 2>/dev/null
  need "HTTPS answers on :443" bash -c "[ \"\$(curl -sk -m 3 -o /dev/null -w %{http_code} https://127.0.0.1/)\" = 200 ]"
  need "certificate has SAN DNS:localhost and verifies for https://localhost" bash -c "openssl x509 -in $crt -noout -ext subjectAltName | grep -q 'DNS:localhost' && curl -s -m 3 --cacert $crt -o /dev/null https://localhost/"
  need "backend sees X-Forwarded-Proto: https" bash -c "curl -sk -m 3 https://127.0.0.1/headers | grep -qi '^X-Forwarded-Proto: https'"
  need "backend sees X-Forwarded-For: 127.0.0.1" bash -c "curl -sk -m 3 https://127.0.0.1/headers | grep -qi '^X-Forwarded-For: 127.0.0.1'"
  need "http://:80 redirects with 301 to https, path kept" bash -c "h=\$(curl -s -m 3 -I http://127.0.0.1/some/path); grep -q ' 301' <<<\"\$h\" && grep -qi '^location: https://.*/some/path' <<<\"\$h\""
  need "private key is not world-readable" bash -c "f=\$(grep -ho 'crt [^ ]*' /etc/haproxy/haproxy.cfg | head -1 | cut -d' ' -f2); [ -n \"\$f\" ] && [ -f \"\$f\" ] && [ \"\$(stat -c %a \"\$f\" | tail -c 2)\" = 0 ]"
  rm -f "$crt"
}
solve() {
  mkdir -p /etc/haproxy/certs
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=localhost -addext subjectAltName=DNS:localhost -keyout /tmp/k -out /tmp/c 2>/dev/null
  cat /tmp/c /tmp/k > /etc/haproxy/certs/site.pem; chmod 600 /etc/haproxy/certs/site.pem; rm -f /tmp/c /tmp/k
  sed -i 's|^    bind \*:80|    bind *:80\n    bind *:443 ssl crt /etc/haproxy/certs/site.pem\n    option forwardfor\n    http-request set-header X-Forwarded-Proto https if { ssl_fc }\n    http-request redirect scheme https code 301 unless { ssl_fc }|' /etc/haproxy/haproxy.cfg
  haproxy -c -f /etc/haproxy/haproxy.cfg >/dev/null && systemctl reload haproxy; sleep 1
}
