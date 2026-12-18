ID=dk04; TOPIC=containers; LEVEL=medium; TYPE=fix; TIME=20
TITLE="Container cannot write to its bind mount"
DESC="The 'logger' container runs as the unprivileged user nobody (uid 65534)
and appends a line every second to /data/out.log. /data is a bind mount of
the host directory /srv/appdata, but the writes fail with 'Permission denied'.

Task: let the container write to its data directory. Fix it on the host side:
do not run the container as root, and do not make the directory
world-writable (no chmod 777 / o+w).

Check: sadcheck"
HINTS=("docker logs logger. Then look at ls -ldn /srv/appdata and compare numeric owner/mode with the uid the container runs as (docker inspect -f '{{.Config.User}}' logger)."
       "Inside a container the kernel still compares numeric uids. A bind mount keeps the host's owner and mode.")
SOLUTION="/srv/appdata is root:root mode 700 and the container runs as uid 65534.
chown 65534:65534 /srv/appdata        (keep mode 700)
The running container needs no restart; out.log starts growing."
setup() {
  mkdir -p /srv/appdata; chown root:root /srv/appdata; chmod 700 /srv/appdata
  start_docker; busybox_image
  docker run -d --name logger --restart unless-stopped --user 65534 -v /srv/appdata:/data sadlabs/busybox:latest \
    sh -c 'while true; do date >> /data/out.log || echo "cannot write /data/out.log"; sleep 1; done' >/dev/null
  sleep 3
}
check() {
  need "container 'logger' is running" bash -c '[ "$(docker inspect -f "{{.State.Running}}" logger)" = true ]'
  need "container still runs as uid 65534" bash -c '[ "$(docker inspect -f "{{.Config.User}}" logger)" = 65534 ]'
  need "the container can create files in /data" bash -c 'docker exec -u 65534 logger sh -c "touch /data/.t && rm /data/.t"'
  need "/srv/appdata is not world-writable" bash -c '[ $(( 8#$(stat -c %a /srv/appdata) & 2 )) -eq 0 ]'
  local a b; a=$(stat -c %s /srv/appdata/out.log 2>/dev/null || echo 0); sleep 3; b=$(stat -c %s /srv/appdata/out.log 2>/dev/null || echo 0)
  need "out.log keeps growing" [ "$b" -gt "$a" ]
}
solve() { chown 65534:65534 /srv/appdata; sleep 1; }
