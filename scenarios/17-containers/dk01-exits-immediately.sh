ID=dk01; TOPIC=containers; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Container 'web' exits immediately"
DESC="The 'web' container is supposed to serve the static site in /www with a
tiny HTTP server, but it will not stay up: docker ps shows it restarting or
exited. Docker is already running on this server and the image
sadlabs/busybox:latest is available locally (there is no internet).

Task: make a container named 'web' run and serve /www on host port 8080, so
that curl localhost:8080 returns the page.

Check: sadcheck"
HINTS=("docker ps -a and docker logs web. Check the exit code, and what command the container was created with (docker inspect web)."
       "A container lives only as long as its main process (PID 1) stays in the foreground. busybox httpd forks into the background by default. See 'httpd --help' for the foreground flag.")
SOLUTION="httpd daemonizes, so PID 1 exits and the container stops. Recreate it with the foreground flag:
docker rm -f web
docker run -d --name web -p 8080:80 -v /www:/www sadlabs/busybox:latest httpd -f -p 80 -h /www
curl localhost:8080"
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n'); echo "$tag" > "$SAD/tag"
  mkdir -p /www; echo "<h1>Hello from web $tag</h1>" > /www/index.html
  start_docker; busybox_image
  docker run -d --name web --restart unless-stopped -p 8080:80 -v /www:/www sadlabs/busybox:latest httpd -p 80 -h /www >/dev/null
  sleep 3
}
check() {
  need "container 'web' is running" bash -c '[ "$(docker inspect -f "{{.State.Running}}" web)" = true ]'
  need "container 'web' is not restart-looping" bash -c 'sleep 3; [ "$(docker inspect -f "{{.State.Restarting}}" web)" = false ] && [ "$(docker inspect -f "{{.State.Running}}" web)" = true ]'
  need "curl localhost:8080 returns the page" bash -c 'timeout 10 curl -s localhost:8080 | grep -q "$(cat /root/.sad/tag)"'
}
solve() {
  docker rm -f web >/dev/null
  docker run -d --name web -p 8080:80 -v /www:/www sadlabs/busybox:latest httpd -f -p 80 -h /www >/dev/null; sleep 1
}
