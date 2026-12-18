ID=dk06; TOPIC=containers; LEVEL=medium; TYPE=fix; TIME=25
TITLE="/var/lib/docker is full"
DESC="Docker's data disk (/var/lib/docker) is almost full. It holds, among
other things, the running production container 'prod-db' (restart policy
always) and its image. Over months, other stuff piled up: stopped
containers, old images and container logs.

Task:
  1. Free space so /var/lib/docker is below 60% used, WITHOUT removing the
     running container 'prod-db' or its image.
  2. Make sure container logs can never fill the disk again: configure the
     json-file log driver in /etc/docker/daemon.json with a size limit and a
     file count, and make it effective for new containers.

Check: sadcheck"
HINTS=("df -h /var/lib/docker and docker system df show where the space went. docker ps -a, docker images -a --filter dangling=true."
       "docker container prune and docker image prune remove only unused things. daemon.json needs {\"log-driver\":\"json-file\",\"log-opts\":{\"max-size\":...,\"max-file\":...}} and a dockerd restart (prod-db has a restart policy).")
SOLUTION="docker system df; docker container prune -f; docker image prune -f      (do NOT use 'docker rm -f prod-db' or 'system prune -a --volumes' blindly)
cat > /etc/docker/daemon.json <<J
{\"log-driver\":\"json-file\",\"log-opts\":{\"max-size\":\"10m\",\"max-file\":\"3\"}}
J
systemctl restart docker      (prod-db comes back via its restart policy)
New containers then get LogConfig max-size/max-file."
setup() {
  mkdir -p /var/lib/docker; mkdisk /var/lib/docker 900
  start_docker; busybox_image
  local d; d=$(mktemp -d)
  # prod-db image with a small data layer
  printf 'FROM sadlabs/busybox:latest\nRUN head -c 15000000 /dev/urandom > /dbdata\nCMD ["sh","-c","while true; do echo tick; sleep 30; done"]\n' > $d/Dockerfile
  docker build -q -t sadlabs/proddb:1 $d >/dev/null
  # two generations of a junk image under the same tag: the first becomes dangling
  for i in 1 2; do
    printf 'FROM sadlabs/busybox:latest\nRUN head -c 90000000 /dev/urandom > /blob%s\n' $i > $d/Dockerfile
    docker build -q -t sadlabs/junk:latest $d >/dev/null
  done
  rm -rf $d
  # stopped containers with big logs
  for i in 1 2 3; do
    docker run --name batch-$i sadlabs/busybox:latest sh -c 'head -c 170000000 /dev/zero | tr "\0" "x" | fold -w 400' >/dev/null 2>&1
  done
  docker run -d --name prod-db --restart always sadlabs/proddb:1 >/dev/null
  docker image inspect -f '{{.Id}}' sadlabs/proddb:1 > "$SAD/dbimg"
  docker inspect -f '{{.Id}}' prod-db > "$SAD/dbid"
  rm -f /etc/docker/daemon.json
}
check() {
  need "prod-db container is the original and running" bash -c '[ "$(docker inspect -f "{{.Id}}" prod-db)" = "$(cat /root/.sad/dbid)" ] && [ "$(docker inspect -f "{{.State.Running}}" prod-db)" = true ]'
  need "prod-db image still exists" bash -c '[ "$(docker image inspect -f "{{.Id}}" sadlabs/proddb:1)" = "$(cat /root/.sad/dbimg)" ]'
  need "/var/lib/docker is below 60% used" bash -c '[ "$(df --output=pcent /var/lib/docker | tail -1 | tr -dc 0-9)" -lt 60 ]'
  need "daemon.json sets json-file max-size and max-file" bash -c 'python3 -c "
import json,sys
c=json.load(open(\"/etc/docker/daemon.json\")); o=c.get(\"log-opts\",{})
sys.exit(0 if c.get(\"log-driver\",\"json-file\")==\"json-file\" and o.get(\"max-size\") and o.get(\"max-file\") else 1)"'
  docker rm -f logchk >/dev/null 2>&1
  need "new containers get the log limits" bash -c 'timeout 30 docker run -d --name logchk sadlabs/busybox:latest sleep 30 >/dev/null && docker inspect -f "{{.HostConfig.LogConfig.Config}}" logchk | grep -q max-size && docker inspect -f "{{.HostConfig.LogConfig.Config}}" logchk | grep -q max-file'
  docker rm -f logchk >/dev/null 2>&1
}
solve() {
  docker container prune -f >/dev/null; docker image prune -f >/dev/null
  echo '{"log-driver":"json-file","log-opts":{"max-size":"10m","max-file":"3"}}' > /etc/docker/daemon.json
  systemctl restart docker
  for _ in $(seq 1 50); do docker info >/dev/null 2>&1 && break; sleep 0.3; done; sleep 3
}
