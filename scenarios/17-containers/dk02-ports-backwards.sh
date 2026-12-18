ID=dk02; TOPIC=containers; LEVEL=easy; TYPE=fix; TIME=15
TITLE="Published port mapping is backwards"
DESC="The 'status' container runs a small web app that listens on port 80
INSIDE the container. Someone published it with the host/container ports the
wrong way round, so clients on this server cannot reach it where they should.

Task: host clients must reach the app on port 8080 (curl localhost:8080
returns the page). Recreate the container correctly, keeping its name
('status') and its restart policy.

Check: sadcheck"
HINTS=("docker ps shows the PORTS column, and docker port status shows the mapping. The syntax is -p HOST_PORT:CONTAINER_PORT."
       "Published ports cannot be changed on an existing container. Look at docker inspect status for the restart policy and the volume, then remove and recreate it.")
SOLUTION="-p is HOST:CONTAINER. It was 80:8080, but the app listens on 80 inside, so it must be 8080:80.
docker inspect status   (note RestartPolicy: unless-stopped, mount /srv/status)
docker rm -f status
docker run -d --name status --restart unless-stopped -p 8080:80 -v /srv/status:/www sadlabs/busybox:latest httpd -f -p 80 -h /www"
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n'); echo "$tag" > "$SAD/tag"
  mkdir -p /srv/status; echo "status page $tag" > /srv/status/index.html
  start_docker; busybox_image
  docker run -d --name status --restart unless-stopped -p 80:8080 -v /srv/status:/www sadlabs/busybox:latest httpd -f -p 80 -h /www >/dev/null
  sleep 2
}
check() {
  need "container 'status' exists and runs" bash -c '[ "$(docker inspect -f "{{.State.Running}}" status)" = true ]'
  need "restart policy is still unless-stopped" bash -c '[ "$(docker inspect -f "{{.HostConfig.RestartPolicy.Name}}" status)" = unless-stopped ]'
  need "curl localhost:8080 returns the page" bash -c 'timeout 10 curl -s localhost:8080 | grep -q "$(cat /root/.sad/tag)"'
}
solve() {
  docker rm -f status >/dev/null
  docker run -d --name status --restart unless-stopped -p 8080:80 -v /srv/status:/www sadlabs/busybox:latest httpd -f -p 80 -h /www >/dev/null; sleep 1
}
