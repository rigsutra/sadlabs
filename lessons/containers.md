# Containers with Docker

> Almost every modern service ships as a container, and most container incidents come from a handful of mismatches (foreground process, ports, UIDs, DNS, disk) that are quick to diagnose once you know where to look.

## Concepts

**Images vs containers.** An image is a read-only, layered template: a filesystem plus metadata (default command, user, exposed ports). A container is a running (or stopped) instance of an image with a thin writable layer on top. Deleting a container does not delete its image; two containers from one image share all the read-only layers.

**Layers and the build cache.** Each Dockerfile instruction that changes the filesystem adds a layer. Layers are cached and reused while the instruction and its inputs are unchanged, so put rarely-changing steps (installing packages) before frequently-changing ones (copying source). Only the *build context* (the directory you pass to `docker build`, minus anything in `.dockerignore`) is visible to `COPY` and `ADD`; paths are relative to it.

**PID 1 and the foreground rule.** A container lives exactly as long as its main process (PID 1) runs. If that process daemonizes, forks to the background or simply finishes, the container exits with its exit code. Servers must run in the foreground (`nginx -g 'daemon off;'`, `-f`/`--foreground` flags). PID 1 also gets special signal handling: it ignores signals without handlers, so use an init (`--init`) or exec form (`CMD ["prog"]`) for clean `docker stop`.

**Ports.** A container has its own network namespace. A service listening on a port inside is unreachable from outside until you publish it: `-p HOST:CONTAINER`, host first. Check what the process listens on *inside* (and on which address: `127.0.0.1` inside a container is not reachable from outside, bind to `0.0.0.0`). `EXPOSE` is documentation only.

**Volumes and UIDs.** Data in the writable layer disappears with the container. Bind mounts (`-v /host/dir:/dir`) and named volumes persist. The kernel compares numeric uids, not names: a container running as uid 1000 needs a directory that uid 1000 may write, whatever it is called on the host. Fix ownership or group on the host rather than opening the mode to everyone, and prefer running containers as non-root.

**Networks and DNS.** The default `bridge` network gives containers IP addresses but no name resolution. A user-defined bridge network adds an embedded DNS server (127.0.0.11) so containers resolve each other by container name and network alias. Containers on different networks cannot talk unless connected to both. Inside the network use the container's own port, not the published one.

**Restart policies.** `no` (default), `on-failure[:max]`, `always`, `unless-stopped`. They apply when the main process dies or the daemon restarts; a container you stopped yourself stays stopped under `unless-stopped`. A restart policy brings a crashed process back but cannot tell whether a running process is actually working.

**Healthchecks.** A `HEALTHCHECK` (or `--health-cmd`) runs a command inside the container on an interval; exit 0 is healthy. Status goes `starting` -> `healthy`/`unhealthy` and is shown in `docker ps` and `docker inspect`. Docker only reports it; orchestrators and scripts act on it.

**Logs.** The default `json-file` driver stores everything the process writes to stdout/stderr under `/var/lib/docker/containers/<id>/`, with no limit unless you set `max-size` and `max-file` (per container, or daemon-wide in `/etc/docker/daemon.json`). Daemon settings apply to containers created *after* the daemon restarts. Log into stdout, not files.

**Disk usage.** Images, stopped containers, volumes, build cache and logs all live under the Docker data root. `docker system df` shows the split; the `prune` commands remove only unused objects. "Dangling" images are untagged leftovers of rebuilds.

**Dockerfile instructions.** `FROM` picks the base; `COPY`/`ADD` bring files from the context; `RUN` executes at build time and creates a layer; `ENV` sets variables; `USER` drops privileges; `WORKDIR` sets the directory; `EXPOSE` documents ports; `CMD` is the default command and `ENTRYPOINT` the fixed executable it is appended to. Prefer the exec (JSON array) form of `CMD`/`ENTRYPOINT` so the program is PID 1 and gets signals.

**Environment and configuration.** Containers read settings from environment variables (`-e KEY=value`, `--env-file`) or mounted config files. A variable that is missing in the container is simply empty, so apps often fail in confusing ways. Verify with `docker exec NAME env`.

**Container lifecycle.** `created` -> `running` -> `exited` (or `paused`/`restarting`). `docker stop` sends SIGTERM, then SIGKILL after a grace period; `docker kill` sends SIGKILL at once. `docker rm` deletes the container and its writable layer, not named volumes.

**Resource limits.** `--memory` and `--cpus` constrain a container via cgroups. A container killed with exit code 137 and `OOMKilled=true` in `docker inspect` hit its memory limit.

**Compose.** A compose file describes several services, their networks, volumes, ports and environment in one YAML file. `docker-compose up -d` creates a project-scoped default network, so services reach each other by *service name*. `depends_on` controls start order only, not readiness. Variables used inside a service must be defined under `environment:` (or `env_file:`); `$VAR` in the YAML itself is expanded by compose, `$$VAR` is left for the container.

Example: a minimal compose service with the pieces that most often go wrong.

```yaml
services:
  cache:
    image: example/cache:2
    ports: ["6380:6379"]        # HOST:CONTAINER
    environment: [MODE=standalone]
    restart: unless-stopped
```

## Command toolkit

| Task | Command |
|---|---|
| List containers / including stopped | `docker ps` / `docker ps -a` |
| Why did it exit? | `docker logs --tail 50 NAME`, `docker inspect -f '{{.State.ExitCode}}' NAME` |
| Full configuration | `docker inspect NAME` (use `-f` Go templates) |
| Run detached with port, volume, restart | `docker run -d --name N -p 8080:80 -v /h:/c --restart unless-stopped IMG` |
| Shell inside a running container | `docker exec -it NAME sh` |
| Show published ports | `docker port NAME` |
| Build an image | `docker build -t name:tag DIR` |
| Inspect image layers / history | `docker history IMG`, `docker image ls` |
| Networks | `docker network ls / create / inspect / connect` |
| Change restart policy in place | `docker update --restart=always NAME` |
| Disk usage and cleanup | `docker system df`, `docker container prune`, `docker image prune` |
| Resource view | `docker stats --no-stream`, `docker top NAME` |
| Daemon logs / config | `journalctl -u docker`, `/etc/docker/daemon.json`, `docker info` |
| Compose | `docker-compose config`, `up -d`, `ps`, `logs SERVICE`, `down` |

## Common failure patterns

- **Exits immediately (code 0 or 1):** the main process backgrounded, crashed, or the command is wrong. Read `docker logs` and the exit code, then run the same command in the foreground.
- **Port published but nothing answers:** host and container ports swapped, the app listens on `127.0.0.1` inside, or another process already holds the host port ("address already in use").
- **Permission denied on a mounted directory:** numeric uid/gid mismatch between the process and the host directory; SELinux labels on some distros.
- **`bad address` / name not found between containers:** they sit on the default bridge, or on different networks.
- **Build cannot find a file:** wrong path relative to the context, or the file is excluded by `.dockerignore`.
- **`no space left on device`:** unlimited json logs, stopped containers, old images, build cache.
- **Container "up" but broken:** no healthcheck, so nothing notices; or a restart policy hiding a crash loop (watch the restart count and uptime).
- **Compose: "undefined service", empty or wrong responses:** a typo in a service name, a variable never passed into the container, a leftover container from a previous run holding the port.

## Troubleshooting method

1. `docker ps -a`: is it running, restarting or exited? Note the status and the ports.
2. `docker logs` and exit code: what did the process say before it died?
3. `docker inspect`: compare the real command, user, mounts, networks and restart policy with what you intended.
4. Test from inside (`docker exec`) first, then from the host; this separates app problems from port and network problems.
5. Check the host: `ss -ltnp` for port clashes, `ls -ldn` for ownership, `df -h` and `docker system df` for space, `journalctl -u docker` for the daemon.
6. Change one thing, recreate the container (many settings are fixed at creation), and re-test the original symptom.
7. Make the fix durable: put it in the Dockerfile, compose file or daemon.json, not only in a one-off command.

## Practice

- `dk01`: a container that will not stay running.
- `dk02`: a service that is published on the wrong side of the mapping.
- `dk03`: an image build that stops with an error.
- `dk04`: a non-root container that cannot write to its data directory.
- `dk05`: two containers that cannot reach each other by name.
- `dk06`: a Docker host whose disk filled up.
- `dk07`: a container that should recover from crashes and report its health.
- `dk08`: a multi-service compose stack that refuses to come up.

## Going further

- Dockerfile reference: https://docs.docker.com/reference/dockerfile/
- Dockerfile best practices: https://docs.docker.com/build/building/best-practices/
- Networking overview: https://docs.docker.com/engine/network/
- Volumes and bind mounts: https://docs.docker.com/engine/storage/
- Logging drivers and `json-file` options: https://docs.docker.com/engine/logging/drivers/json-file/
- Restart policies: https://docs.docker.com/engine/containers/start-containers-automatically/
- Compose file reference: https://docs.docker.com/reference/compose-file/
- Daemon configuration: https://docs.docker.com/engine/daemon/
