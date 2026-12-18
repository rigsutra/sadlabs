ID=dk07; TOPIC=containers; LEVEL=medium; TYPE=do; TIME=20
TITLE="Make the 'worker' container self-healing"
DESC="The 'worker' container runs a background job. Right now, if its main
process dies, the container stays dead, and Docker has no idea whether the
job is actually healthy. The job touches /tmp/heartbeat inside the container
every second while it is working.

Task: keep the container name 'worker' and make it
  - restart automatically after a crash (and after a Docker restart, unless
    an operator stopped it on purpose), and
  - report a health status derived from the heartbeat file, so that
    docker inspect shows health 'healthy' while the job runs.

The checker kills the container's main process and expects it to come back
and become healthy again (allow it up to a minute).

Check: sadcheck"
HINTS=("docker run has --restart and --health-cmd / --health-interval / --health-retries. docker update can change the restart policy of an existing container, but a health check cannot be added to one."
       "The health command must exit 0 when healthy, e.g. test -f /tmp/heartbeat. A short --health-interval (2s) makes it become healthy quickly. docker inspect -f '{{.State.Health.Status}}' worker.")
SOLUTION="Recreate the container with both settings:
docker rm -f worker
docker run -d --name worker --restart unless-stopped --health-cmd 'test -f /tmp/heartbeat' --health-interval 2s --health-retries 2 sadlabs/busybox:latest sh -c 'while true; do touch /tmp/heartbeat; sleep 1; done'
(Alternatively put HEALTHCHECK in a Dockerfile.) docker ps then shows (healthy)."
setup() {
  start_docker; busybox_image
  docker run -d --name worker sadlabs/busybox:latest sh -c 'while true; do touch /tmp/heartbeat; sleep 1; done' >/dev/null
  sleep 2
}
check() {
  need "container 'worker' is running" bash -c '[ "$(docker inspect -f "{{.State.Running}}" worker)" = true ]'
  need "restart policy is always/unless-stopped/on-failure" bash -c 'docker inspect -f "{{.HostConfig.RestartPolicy.Name}}" worker | grep -qE "^(always|unless-stopped|on-failure)$"'
  need "a health check is configured" bash -c '[ -n "$(docker inspect -f "{{if .Config.Healthcheck}}yes{{end}}" worker)" ]'
  need "health status becomes healthy" bash -c 'for _ in $(seq 1 30); do [ "$(docker inspect -f "{{.State.Health.Status}}" worker 2>/dev/null)" = healthy ] && exit 0; sleep 1; done; exit 1'
  # only crash-test if the policy is there, so a bare container is not killed
  if docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' worker 2>/dev/null | grep -qE '^(always|unless-stopped|on-failure)$'; then
    local p0 p1; p0=$(docker inspect -f '{{.State.Pid}}' worker); sleep 12; kill -9 "$p0" 2>/dev/null
    need "container comes back after its main process is killed" bash -c 'for _ in $(seq 1 40); do p=$(docker inspect -f "{{.State.Pid}}" worker); [ "$p" != 0 ] && [ "$p" != '"$p0"' ] && [ "$(docker inspect -f "{{.State.Running}}" worker)" = true ] && exit 0; sleep 1; done; exit 1'
    need "and is healthy again" bash -c 'for _ in $(seq 1 40); do [ "$(docker inspect -f "{{.State.Health.Status}}" worker 2>/dev/null)" = healthy ] && exit 0; sleep 1; done; exit 1'
  else bad "container comes back after its main process is killed"; fi
}
solve() {
  docker rm -f worker >/dev/null
  docker run -d --name worker --restart unless-stopped --health-cmd 'test -f /tmp/heartbeat' --health-interval 2s --health-retries 2 \
    sadlabs/busybox:latest sh -c 'while true; do touch /tmp/heartbeat; sleep 1; done' >/dev/null; sleep 1
}
