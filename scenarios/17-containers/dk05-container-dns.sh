ID=dk05; TOPIC=containers; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Containers cannot find each other by name"
DESC="Two containers run on this server: 'api' (listens on port 8000) and
'web', which calls the api by its NAME:

  docker exec web wget -qO- http://api:8000/     # bad address 'api'

Both were started with plain 'docker run' and no network options.

Task: make the name 'api' resolve from 'web' so that command prints the api's
answer. Keep both containers running (the api must not lose its data or
be rebuilt from a different image).

Check: sadcheck"
HINTS=("docker network ls and docker network inspect bridge. Does the default bridge network provide name resolution between containers?"
       "User-defined networks have an embedded DNS server. docker network create / docker network connect work on running containers.")
SOLUTION="The default bridge has no DNS by name. Use a user-defined network:
docker network create appnet
docker network connect appnet api
docker network connect appnet web
docker exec web wget -qO- http://api:8000/"
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n'); echo "$tag" > "$SAD/tag"
  mkdir -p /srv/api; echo "api answer $tag" > /srv/api/index.html
  start_docker; busybox_image
  docker run -d --name api -v /srv/api:/www sadlabs/busybox:latest httpd -f -p 8000 -h /www >/dev/null
  docker run -d --name web sadlabs/busybox:latest sleep 100000 >/dev/null
  sleep 2
}
check() {
  need "container 'api' is running" bash -c '[ "$(docker inspect -f "{{.State.Running}}" api)" = true ]'
  need "container 'web' is running" bash -c '[ "$(docker inspect -f "{{.State.Running}}" web)" = true ]'
  need "web reaches the api by name" bash -c 'timeout 15 docker exec web wget -qO- http://api:8000/ | grep -q "$(cat /root/.sad/tag)"'
}
solve() {
  docker network create appnet >/dev/null
  docker network connect appnet api; docker network connect appnet web; sleep 1
}
