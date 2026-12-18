ID=cp06; TOPIC=capstones; LEVEL=master; TYPE=project; TIME=90
TITLE="Capstone: containerize the quotes app and ship it with Compose"
DESC="The 'quotes' app still runs by hand on an old VM. Your job: put it in a container, run it
with docker compose, move its data over, and ship release 1.1 without losing anything.
Docker runs inside this server (sudo docker ..., or just docker as admin in a new shell).
There is no internet: build FROM sadlabs/busybox:latest (busybox sh, httpd, wget).

The app lives in /opt/quotes (read /opt/quotes/README.txt first). It is a busybox httpd site
with CGI scripts that must listen on port 8080 and keep its data in \$DATA_DIR (default /data).

1. The image: write /opt/quotes/Dockerfile and build it as quotes:1.0.
   - the app goes to /app; httpd runs in the foreground on 8080 serving /app/www
   - the container runs as a non-root user and can still write to /data
   - a HEALTHCHECK that uses /cgi-bin/health
   - /opt/quotes/.env and /opt/quotes/secrets/ must never end up in any image (.dockerignore)
2. The stack: /opt/quotes/docker-compose.yml with one service named 'web':
   - published on host port 8090
   - QUOTES_TOKEN passed in at runtime from /opt/quotes/.env (not baked into the image)
   - a named volume mounted at /data
   - restart policy unless-stopped, and json-file logs capped with max-size
   - it must come up healthy with: cd /opt/quotes && docker-compose up -d
3. Migration and release:
   - import the old VM's quotes (/srv/quotes/quotes.txt) into the volume; new POSTs must still work
   - data survives docker-compose down / up (the checker does that)
   - release 1.1: set app/VERSION to 1.1, build quotes:1.1, keep quotes:1.0 for rollback,
     and run 1.1 in the stack. /cgi-bin/version must answer 1.1

Check: sadcheck (it takes a minute: it restarts your stack)"
HINTS=("Start small: docker build -t quotes:1.0 /opt/quotes, then docker run --rm -p 8090:8080 quotes:1.0 and curl it. busybox httpd needs -f to stay in the foreground: httpd -f -p 8080 -h /app/www"
       "A named volume copies the ownership of the image's /data the first time it's used. Create /data in the Dockerfile (RUN mkdir -p /data && chown 65534:65534 /data) before USER 65534. Check health with docker inspect --format '{{.State.Health.Status}}'."
       "Compose v1 reads /opt/quotes/.env for \${VAR} substitution, or use env_file: .env. Logging: logging: {driver: json-file, options: {max-size: '10m', max-file: '3'}}."
       "To load data into the volume as the right user: docker-compose exec -T web sh -c 'cat >> /data/quotes.txt' < /srv/quotes/quotes.txt"
       "Release: edit app/VERSION, docker build -t quotes:1.1 ., change image: to quotes:1.1, docker-compose up -d. Roll back by switching the tag back.")
SOLUTION="Dockerfile:
  FROM sadlabs/busybox:latest
  COPY app /app
  RUN mkdir -p /data && chown 65534:65534 /data
  ENV DATA_DIR=/data
  USER 65534
  EXPOSE 8080
  HEALTHCHECK --interval=5s --timeout=3s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:8080/cgi-bin/health || exit 1
  CMD [\"httpd\", \"-f\", \"-p\", \"8080\", \"-h\", \"/app/www\"]
.dockerignore: .env, secrets/, *.key, docker-compose.yml
docker-compose.yml:
  version: '3.7'
  services:
    web:
      build: .
      image: quotes:1.0
      ports: ['8090:8080']
      env_file: .env
      volumes: ['quotes-data:/data']
      restart: unless-stopped
      logging: {driver: json-file, options: {max-size: '10m', max-file: '3'}}
  volumes:
    quotes-data:
Then: docker-compose build && docker-compose up -d; docker-compose exec -T web sh -c 'cat >> /data/quotes.txt' < /srv/quotes/quotes.txt;
echo 1.1 > app/VERSION; docker build -t quotes:1.1 .; set image: quotes:1.1; docker-compose up -d.
Why: images are immutable and versioned, secrets arrive at runtime, state lives in volumes, and a tag switch is your rollback."

QDIR=/opt/quotes
compose() { (cd "$QDIR" && timeout 120 docker-compose "$@"); }
web_id() { compose ps -q web 2>/dev/null | head -1; }

setup() {
  start_docker || return 1
  busybox_image
  usermod -aG docker admin
  mkdir -p $QDIR/app/www/cgi-bin $QDIR/secrets /srv/quotes
  echo 1.0 > $QDIR/app/VERSION
  cat > $QDIR/app/www/index.html <<'H'
<html><body><h1>Quotes</h1><p>GET /cgi-bin/quotes lists quotes. POST /cgi-bin/quotes?token=... adds one.</p></body></html>
H
  cat > $QDIR/app/www/cgi-bin/quotes <<'S'
#!/bin/sh
D=${DATA_DIR:-/data}; F=$D/quotes.txt
if [ "$REQUEST_METHOD" = POST ]; then
  if [ -z "$QUOTES_TOKEN" ] || [ "$QUERY_STRING" != "token=$QUOTES_TOKEN" ]; then
    printf 'Status: 403 Forbidden\nContent-Type: text/plain\n\nbad token\n'; exit 0
  fi
  if head -c "${CONTENT_LENGTH:-0}" | tr -d '\r' >> "$F" && echo >> "$F"; then
    printf 'Content-Type: text/plain\n\nsaved\n'
  else
    printf 'Status: 500 Internal Server Error\nContent-Type: text/plain\n\ncannot write %s\n' "$F"
  fi
  exit 0
fi
printf 'Content-Type: text/plain\n\n'; sed '/^$/d' "$F" 2>/dev/null
S
  cat > $QDIR/app/www/cgi-bin/health <<'S'
#!/bin/sh
D=${DATA_DIR:-/data}
if [ -d "$D" ] && [ -w "$D" ] && { [ ! -e "$D/quotes.txt" ] || [ -w "$D/quotes.txt" ]; }; then
  printf 'Content-Type: text/plain\n\nok\n'
else
  printf 'Status: 500 Internal Server Error\nContent-Type: text/plain\n\n%s is not writable\n' "$D"
fi
S
  cat > $QDIR/app/www/cgi-bin/version <<'S'
#!/bin/sh
printf 'Content-Type: text/plain\n\n'; cat /app/VERSION
S
  chmod 755 $QDIR/app/www/cgi-bin/*
  local tok; tok=$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n')
  echo "QUOTES_TOKEN=$tok" > $QDIR/.env
  echo "$tok" > $SAD/cp06.token; chmod 600 $SAD/cp06.token
  printf -- '-----BEGIN OPENSSH PRIVATE KEY-----\nsadlabs-cp06-deploy-key-%s\n-----END OPENSSH PRIVATE KEY-----\n' "$tok" > $QDIR/secrets/deploy.key
  cat > $QDIR/README.txt <<'R'
quotes: a tiny quote board (busybox httpd + CGI)

  run:      httpd -f -p 8080 -h /app/www        (with the app copied to /app)
  needs:    DATA_DIR (default /data), writable by the user httpd runs as
            QUOTES_TOKEN, the shared secret for adding quotes (see .env, never commit or bake it)
  routes:   GET  /cgi-bin/quotes                list quotes
            POST /cgi-bin/quotes?token=TOKEN    add one (request body = the quote)
            GET  /cgi-bin/health                200 when DATA_DIR is writable
            GET  /cgi-bin/version               the release in /app/VERSION
R
  cat > /srv/quotes/quotes.txt <<'Q'
Simplicity is prerequisite for reliability.
Hope is not a strategy.
If it hurts, do it more often.
Everything fails, all the time.
You build it, you run it.
Q
  chown -R admin:admin $QDIR
}

check() {
  local tok cid img st i mark
  tok=$(cat $SAD/cp06.token 2>/dev/null)

  milestone "1. The image"
  need "Dockerfile exists" test -f $QDIR/Dockerfile
  need "image quotes:1.0 exists" docker image inspect quotes:1.0
  need ".dockerignore keeps out .env and secrets/" bash -c "grep -qE '^\s*/?\.env\s*$' $QDIR/.dockerignore && grep -qE '^\s*/?secrets/?(\*\*?)?\s*$' $QDIR/.dockerignore"
  for img in quotes:1.0 quotes:1.1; do
    docker image inspect $img >/dev/null 2>&1 || continue
    need "$img runs as a non-root user" bash -c "u=\$(docker image inspect -f '{{.Config.User}}' $img); [ -n \"\$u\" ] && [ \"\${u%%:*}\" != 0 ] && [ \"\${u%%:*}\" != root ]"
    need "$img has a HEALTHCHECK" bash -c "docker image inspect -f '{{json .Config.Healthcheck}}' $img | grep -q health"
    need "$img contains no token and no deploy key" bash -c "! { docker save $img 2>/dev/null | grep -aqE '$tok|sadlabs-cp06-deploy-key'; }"
  done

  milestone "2. The stack"
  need "docker-compose.yml is valid" compose config -q
  cid=$(web_id)
  if [ -z "$cid" ]; then bad "service 'web' is running (docker-compose ps)"; else
    ok "service 'web' is running"
    for i in $(seq 1 45); do st=$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{end}}' "$cid" 2>/dev/null); [ "$st" = healthy ] && break; sleep 1; done
    need "web container is healthy" test "$st" = healthy
    need "restart policy is unless-stopped" test "$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' "$cid")" = unless-stopped
    need "json-file logs with max-size" bash -c "[ \"\$(docker inspect -f '{{.HostConfig.LogConfig.Type}}' $cid)\" = json-file ] && docker inspect -f '{{index .HostConfig.LogConfig.Config \"max-size\"}}' $cid | grep -q ."
    need "a named volume is mounted at /data" bash -c "docker inspect -f '{{range .Mounts}}{{.Type}} {{.Destination}}{{\"\\n\"}}{{end}}' $cid | grep -qx 'volume /data'"
    need "host port 8090 serves the app" bash -c "curl -sf --max-time 5 http://127.0.0.1:8090/ | grep -q Quotes"
    need "token comes from the runtime environment" bash -c "docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' $cid | grep -qx 'QUOTES_TOKEN=$tok'"
    need "POST with the token is accepted" bash -c "curl -sf --max-time 5 -d 'checker quote' 'http://127.0.0.1:8090/cgi-bin/quotes?token=$tok' | grep -q saved"
    need "POST with a wrong token is rejected (403)" test "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -d x 'http://127.0.0.1:8090/cgi-bin/quotes?token=nope')" = 403
  fi

  milestone "3. Migration and release"
  need "old quotes were imported" bash -c "q=\$(curl -s --max-time 5 http://127.0.0.1:8090/cgi-bin/quotes); while read -r l; do grep -qxF \"\$l\" <<< \"\$q\" || exit 1; done < /srv/quotes/quotes.txt"
  need "quotes:1.0 kept for rollback, quotes:1.1 built" bash -c "docker image inspect quotes:1.0 && docker image inspect quotes:1.1"
  need "app/VERSION is 1.1" bash -c "[ \"\$(tr -d '[:space:]' < $QDIR/app/VERSION)\" = 1.1 ]"
  if [ -n "$cid" ]; then
    need "the stack runs quotes:1.1" test "$(docker inspect -f '{{.Config.Image}}' "$cid")" = quotes:1.1
    need "/cgi-bin/version answers 1.1" bash -c "[ \"\$(curl -s --max-time 5 http://127.0.0.1:8090/cgi-bin/version | tr -d '[:space:]')\" = 1.1 ]"
    mark="persist-$RANDOM-$RANDOM"
    curl -s --max-time 5 -d "$mark" "http://127.0.0.1:8090/cgi-bin/quotes?token=$tok" >/dev/null
    compose down >/dev/null 2>&1; compose up -d >/dev/null 2>&1
    cid=$(web_id)
    for i in $(seq 1 45); do curl -sf --max-time 2 http://127.0.0.1:8090/cgi-bin/quotes 2>/dev/null | grep -qx "$mark" && break; sleep 1; done
    need "data survives docker-compose down / up" bash -c "curl -s --max-time 5 http://127.0.0.1:8090/cgi-bin/quotes | grep -qx '$mark'"
  else
    bad "the stack runs quotes:1.1"
  fi
}

solve() {
  cd $QDIR || return 1
  cat > Dockerfile <<'D'
FROM sadlabs/busybox:latest
COPY app /app
RUN mkdir -p /data && chown 65534:65534 /data
ENV DATA_DIR=/data
USER 65534
EXPOSE 8080
HEALTHCHECK --interval=5s --timeout=3s --retries=3 CMD wget -q -O /dev/null http://127.0.0.1:8080/cgi-bin/health || exit 1
CMD ["httpd", "-f", "-p", "8080", "-h", "/app/www"]
D
  printf '.env\nsecrets/\n*.key\ndocker-compose.yml\n' > .dockerignore
  cat > docker-compose.yml <<'Y'
version: '3.7'
services:
  web:
    build: .
    image: quotes:1.0
    ports: ['8090:8080']
    env_file: .env
    volumes: ['quotes-data:/data']
    restart: unless-stopped
    logging:
      driver: json-file
      options: {max-size: '10m', max-file: '3'}
volumes:
  quotes-data:
Y
  docker build -q -t quotes:1.0 . >/dev/null
  compose up -d >/dev/null 2>&1
  for _ in $(seq 1 30); do curl -sf http://127.0.0.1:8090/cgi-bin/health >/dev/null 2>&1 && break; sleep 1; done
  compose exec -T web sh -c 'cat >> /data/quotes.txt' < /srv/quotes/quotes.txt
  echo 1.1 > app/VERSION
  docker build -q -t quotes:1.1 . >/dev/null
  sed -i 's/image: quotes:1.0/image: quotes:1.1/' docker-compose.yml
  compose up -d >/dev/null 2>&1
  for _ in $(seq 1 30); do curl -sf http://127.0.0.1:8090/cgi-bin/health >/dev/null 2>&1 && break; sleep 1; done
  chown -R admin:admin $QDIR
}
