ID=dk03; TOPIC=containers; LEVEL=medium; TYPE=fix; TIME=20
TITLE="docker build fails for the 'shop' image"
DESC="The build context /opt/shop holds a small static site, a Dockerfile and
a .dockerignore. The base image sadlabs/busybox:latest is local (no internet).

  cd /opt/shop && docker build -t shop:1 .     # fails

Task: make 'docker build -t shop:1 /opt/shop' succeed so that a container
started from shop:1 serves the shop's index page on its port 80 and also
/health.txt. Fix the build inputs, not the application files' contents.

Check: sadcheck"
HINTS=("Read the error: it names the path COPY could not find. Compare the Dockerfile with what is actually in /opt/shop (ls -R)."
       "A file that is listed in .dockerignore is not sent to the daemon, so COPY cannot see it. Two separate problems here.")
SOLUTION="Two bugs: COPY src/ does not exist (the files live in app/), and .dockerignore excludes app/health.txt which the Dockerfile copies.
Fix Dockerfile:  COPY app/ /www/     and remove the app/health.txt line from /opt/shop/.dockerignore.
docker build -t shop:1 /opt/shop"
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n'); echo "$tag" > "$SAD/tag"
  mkdir -p /opt/shop/app; echo "<h1>Shop $tag</h1>" > /opt/shop/app/index.html; echo ok > /opt/shop/app/health.txt
  echo "scratch notes" > /opt/shop/NOTES.txt
  cat > /opt/shop/Dockerfile <<'D'
FROM sadlabs/busybox:latest
COPY src/ /www/
COPY app/health.txt /www/health.txt
EXPOSE 80
CMD ["httpd", "-f", "-p", "80", "-h", "/www"]
D
  printf 'NOTES.txt\n.git\napp/health.txt\n' > /opt/shop/.dockerignore
  start_docker; busybox_image
}
check() {
  need "docker build -t shop:1 succeeds" bash -c 'cd /opt/shop && timeout 120 docker build -t shop:1 /opt/shop'
  docker rm -f shopchk >/dev/null 2>&1
  need "container from shop:1 starts" bash -c 'timeout 30 docker run -d --name shopchk -p 18080:80 shop:1 && sleep 1'
  need "serves the shop index page" bash -c 'timeout 10 curl -s localhost:18080/ | grep -q "$(cat /root/.sad/tag)"'
  need "serves /health.txt" bash -c '[ "$(timeout 10 curl -s localhost:18080/health.txt)" = ok ]'
  docker rm -f shopchk >/dev/null 2>&1
}
solve() {
  sed -i 's|COPY src/ /www/|COPY app/ /www/|' /opt/shop/Dockerfile
  sed -i '/health.txt/d' /opt/shop/.dockerignore
  docker build -t shop:1 /opt/shop >/dev/null
}
