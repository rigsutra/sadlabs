ID=dk08; TOPIC=containers; LEVEL=hard; TYPE=fix; TIME=30
TITLE="docker-compose stack will not come up"
DESC="/opt/stack/docker-compose.yml (compose file format v3, used with the
classic docker-compose 1.29 tool) defines a 'frontend' and a 'backend'
service. The frontend fetches the page from the backend and returns it.
Whoever wrote it left several mistakes, and a leftover container from an
earlier attempt is still around.

Task: bring the stack up from /opt/stack so that http://localhost:8088/
returns the page served via frontend -> backend. Keep using docker-compose
and the file in /opt/stack (the backend must not be published on the host).

Check: sadcheck"
HINTS=("Run 'docker-compose up -d' in /opt/stack and read each error in turn. docker-compose config validates the file."
       "After it starts: docker-compose logs frontend, docker ps -a, docker port. A page that is empty usually means the frontend script had no usable BACKEND_* variables.")
SOLUTION="1) links/env refer to 'backend-svc' but the service is called 'backend' -> fix both.
2) BACKEND_PORT is not set for the frontend -> add BACKEND_PORT=8000 under environment.
3) host port 8088 is held by the leftover container 'oldfront' -> docker rm -f oldfront.
cd /opt/stack && docker-compose up -d && curl localhost:8088"
setup() {
  local tag; tag=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n'); echo "$tag" > "$SAD/tag"
  mkdir -p /opt/stack/backend /opt/stack/frontend
  echo "backend page $tag" > /opt/stack/backend/index.html
  cat > /opt/stack/frontend/serve.sh <<'S'
#!/bin/sh
# answers every request with the backend's page
while true; do
  { printf 'HTTP/1.0 200 OK\r\nContent-Type: text/plain\r\n\r\n'; wget -qO- "http://$BACKEND_HOST:$BACKEND_PORT/"; } | nc -l -p 80
done
S
  chmod +x /opt/stack/frontend/serve.sh
  cat > /opt/stack/docker-compose.yml <<'Y'
version: "3.7"
services:
  backend:
    image: sadlabs/busybox:latest
    command: httpd -f -p 8000 -h /www
    volumes:
      - ./backend:/www:ro
  frontend:
    image: sadlabs/busybox:latest
    command: sh /app/serve.sh
    ports:
      - "8088:80"
    links:
      - backend-svc
    environment:
      - BACKEND_HOST=backend-svc
    volumes:
      - ./frontend:/app:ro
    depends_on:
      - backend
Y
  start_docker; busybox_image
  docker run -d --name oldfront -p 8088:80 sadlabs/busybox:latest sleep 100000 >/dev/null
}
check() {
  need "docker-compose file still exists" test -f /opt/stack/docker-compose.yml
  need "backend and frontend are running as a compose project" bash -c '[ "$(docker ps --filter label=com.docker.compose.project --format "{{.Names}}" | grep -cE "backend|frontend")" -ge 2 ]'
  need "backend is not published on the host" bash -c '! docker ps --filter label=com.docker.compose.service=backend --format "{{.Ports}}" | grep -q "0.0.0.0"'
  need "http://localhost:8088/ returns the backend page via the frontend" bash -c 'timeout 15 curl -s localhost:8088/ | grep -q "$(cat /root/.sad/tag)"'
}
solve() {
  docker rm -f oldfront >/dev/null
  sed -i 's/backend-svc/backend/g' /opt/stack/docker-compose.yml
  sed -i 's/      - BACKEND_HOST=backend/&\n      - BACKEND_PORT=8000/' /opt/stack/docker-compose.yml
  ( cd /opt/stack && docker-compose up -d >/dev/null 2>&1 ); sleep 2
}
