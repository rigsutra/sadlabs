# Load Balancing with HAProxy

> Why it matters: one server is a single point of failure and a capacity ceiling. A load balancer spreads traffic, hides failed nodes, terminates TLS and lets you deploy or patch machines without users noticing. Misconfigured balancers cause the worst kind of outage: partial, intermittent failures.

## Concepts

- **L4 vs L7**: in `mode tcp` HAProxy forwards bytes and knows only addresses and ports (databases, TLS passthrough). In `mode http` it parses requests, so it can route by host/path, add headers, set cookies, redirect and run HTTP health checks.
- **Frontends and backends**: a `frontend` binds addresses and decides where a request goes (`default_backend`, `use_backend` with ACLs). A `backend` holds the `server` lines and the balancing policy. The names must match exactly. `listen` merges both in one section.
- **Balance algorithms**: `roundrobin` (rotate, honours weights), `leastconn` (fewest open connections, good for long sessions), `source` (hash of client IP), `uri` / `hdr()` (hash of request parts, good for caches).
- **Health checks**: without `check`, HAProxy assumes every server is up. TCP checks only prove the port is open; `option httpchk` proves the application answers. `inter`, `fall`, `rise` set the probe interval and how many failures or successes flip the state.
- **Persistence (stickiness)**: needed when state lives in one backend. Options: a cookie inserted by HAProxy (`cookie NAME insert` plus a value per server), or a stick-table keyed on source IP or a session id.
- **Weights**: `weight N` on a server sets its share of traffic. Useful for unequal hardware and gradual rollouts.
- **TLS termination**: HAProxy holds the certificate, decrypts, and talks plain HTTP (or re-encrypts) to backends. The PEM bundle contains certificate (plus chain) and private key. Modern clients check the SAN, not the CN.
- **Forwarded headers**: backends see the balancer as the client. `option forwardfor` adds `X-Forwarded-For`; set `X-Forwarded-Proto` yourself so apps know the original scheme.
- **Timeouts**: `timeout connect`, `client`, `server` (and `queue`, `http-request`) are mandatory in practice. Too short: random 504s on slow endpoints. Missing: stuck connections pile up.
- **Runtime API**: a `stats socket` with `level admin` accepts commands (`show stat`, `show servers state`, `set server b/s state drain|maint|ready`, `set server b/s weight N`) without touching the config file or the process.
- **Graceful reload**: `systemctl reload haproxy` starts new workers with the new config, old workers finish their connections. The master PID stays, no dropped connections. A restart cuts them.
- **Connection draining**: `drain` stops new sessions but lets existing ones finish (persistent clients can still be routed to it). `maint` stops all new traffic. Fix, then set `ready`.

### Anatomy of a configuration

```
global
    log /dev/log local0
    stats socket /run/haproxy/x.sock mode 660 level admin   # runtime API

defaults
    mode http
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend public
    bind *:80
    acl is_api path_beg /api
    use_backend api_pool if is_api
    default_backend web_pool

backend web_pool
    balance leastconn
    option httpchk GET /healthz
    server w1 10.0.0.11:8080 check
    server w2 10.0.0.12:8080 check backup
```

Reading order: `global` (process-wide), `defaults` (inherited by sections below it),
then each frontend and backend. A server marked `backup` only receives traffic when every
non-backup server is down.

### Reading the stats

`show stat` prints CSV: one row per frontend, backend and server. Watch `status` (UP, DOWN, DRAIN, MAINT),
`scur` (current sessions), `stot` (total sessions), `hrsp_5xx` (5xx responses) and `check_status`
(why a check failed, for example L7STS means the HTTP status was wrong).

### Rolling maintenance, in order

1. Drain the node (no new sessions).
2. Wait until its current sessions reach zero.
3. Patch or restart it.
4. Confirm it passes health checks locally.
5. Set it back to `ready` and watch its counters rise.

## Command toolkit

| Task | Command |
|---|---|
| Validate config | `haproxy -c -f /etc/haproxy/haproxy.cfg` |
| Apply without dropping traffic | `systemctl reload haproxy` |
| Service state and recent errors | `systemctl status haproxy`, `journalctl -u haproxy -e` |
| Who listens | `ss -ltnp` |
| Runtime API (no socat needed) | `echo "show stat" \| nc -U -N /path/to.sock` |
| Server states | `echo "show servers state" \| nc -U -N SOCK` |
| Change a server live | `echo "set server BACKEND/SRV state drain" \| nc -U -N SOCK` |
| Count distribution | `for i in $(seq 30); do curl -s URL; done \| sort \| uniq -c` |
| Show response headers | `curl -sI URL` |
| Keep a cookie between requests | `curl -c jar -b jar URL` |
| Inspect a served certificate | `openssl s_client -connect HOST:443 </dev/null \| openssl x509 -noout -subject -ext subjectAltName` |
| Make a self-signed cert | `openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=NAME -addext subjectAltName=DNS:NAME -keyout k -out c` |
| Probe a backend directly | `curl -s http://127.0.0.1:PORT/` |

## Common failure patterns

- Service refuses to start: a config error (typo, unknown backend, invalid bind, unreadable certificate). `haproxy -c` names the line.
- Address already in use: another daemon (nginx, an old haproxy) owns the port.
- 503 Service Unavailable: no server is up in the backend (all checks failed, or none defined). 502: a server closed the connection or sent garbage. 504: server timeout.
- Intermittent errors that hit about 1 in N requests: one of N servers is dead and nobody checks it.
- Users logged out randomly: no persistence while sessions live in one backend's memory.
- Redirect loops after enabling HTTPS: the backend sees plain HTTP and redirects again because nobody told it the original scheme.
- Client IP in logs is always the balancer: forwarded headers missing or the app ignores them.
- Config edits "do nothing": you edited but did not reload, or reloaded a config that failed validation.
- Dropped connections during a change: a restart was used where a reload or drain would do.

## Troubleshooting method

1. Is it listening? `ss -ltnp`, `systemctl status`. If not, read the journal and run `haproxy -c`.
2. Reproduce with curl against the balancer, then against each backend directly. Compare.
3. Measure, do not guess: a 30-request loop shows distribution and failure ratio instantly.
4. Ask the runtime API what HAProxy believes: which servers are UP/DOWN/DRAIN, current weights, session counts.
5. Read the status code: 5xx tells you who failed (503 no server, 502 bad answer, 504 slow).
6. Change one thing, validate, reload (not restart), re-measure.

## Practice

Run `./sad list load-balancing` on the host. The scenarios are ha01 to ha05:

- ha01: a balancer that will not start.
- ha02: requests failing though most backends are fine.
- ha03: control who gets which traffic, and keep clients together.
- ha04: secure the front door.
- ha05: take a node out for maintenance live.

## Going further

- HAProxy configuration manual: https://docs.haproxy.org/2.6/configuration.html
- Runtime API (management guide): https://docs.haproxy.org/2.6/management.html
- HAProxy starter guide: https://docs.haproxy.org/2.6/intro.html
- HAProxy blog and config tutorials: https://www.haproxy.com/documentation/
