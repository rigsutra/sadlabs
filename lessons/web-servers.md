# Web Servers: nginx, Proxies & TLS

> Why it matters: nginx is the front door of most stacks; a bad config, permission or upstream turns into a user-visible outage within seconds.

## Concepts

### How nginx is configured
`/etc/nginx/nginx.conf` includes `conf.d/*.conf` and `sites-enabled/*` (Debian). Config is hierarchical: `http` contains `server` blocks, which contain `location` blocks. Directives are inherited downward unless overridden.

```nginx
server {
    listen 80;
    server_name shop.local;
    root /var/www/shop;
    index index.html;

    location / { try_files $uri $uri/ =404; }
    location /api/ { proxy_pass http://127.0.0.1:9000/; }
}
```
Always validate before applying, then reload without dropping connections:

```bash
nginx -t                       # syntax + file checks, prints the offending line
systemctl reload nginx
nginx -T | less                # full effective config
```
Debian enables a site by symlinking from `sites-available` into `sites-enabled`; a leftover `default` site can conflict with yours (duplicate `listen`/`server_name`).

### Why nginx will not start
Read `systemctl status nginx` and `journalctl -u nginx`, then `nginx -t`. Typical causes: syntax error, duplicate server or default_server, missing include or certificate file, and `bind() ... failed (98: Address already in use)` because another process owns port 80. Find it with `ss -ltnp 'sport = :80'`, stop it, and make sure it is disabled so it does not return at boot (`systemctl disable --now`).

### Static content and 403
nginx workers run as `www-data`. A 403 means nginx found the path but may not read it, or there is no index file and directory listing is off. Check: execute (`x`) on every parent directory, read on the files, correct `root`/`index`, and file ownership. `namei -l /var/www/site/index.html` shows each step. Also look at `/var/log/nginx/error.log`, which states the reason ("permission denied" vs "directory index is forbidden"). Never fix by making things world-writable.

### Reverse proxy and 502/504
`proxy_pass` forwards to an upstream. Statuses tell you where to look:
- 502 Bad Gateway: nginx cannot get a valid reply, usually because the upstream is down, on another port/socket, or crashed. Test directly: `curl -v http://127.0.0.1:PORT/`.
- 504 Gateway Timeout: upstream too slow; see `proxy_read_timeout`, `proxy_connect_timeout`.
- 404 from upstream versus nginx: check trailing slashes in `proxy_pass` (with a URI, the matched prefix is replaced).

The error log line `connect() failed (111: Connection refused) while connecting to upstream` names the address nginx tried. Compare to what the backend listens on and what its systemd unit says.

### Limits
`client_max_body_size` defaults to 1 MB. Larger request bodies receive `413 Request Entity Too Large`. Set it in `http`, `server` or `location`. For uploads through a proxy also consider `proxy_request_buffering`, `proxy_read_timeout` and `client_body_timeout`. Change one limit without removing other settings, as timeouts protect against slow clients.

### TLS
A certificate binds a name to a public key; the private key stays on the server.

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -keyout /etc/nginx/tls/site.key -out /etc/nginx/tls/site.crt \
  -subj "/CN=shop.local"
chmod 600 /etc/nginx/tls/site.key
```
```nginx
server { listen 80; return 301 https://$host$request_uri; }
server {
    listen 443 ssl;
    ssl_certificate     /etc/nginx/tls/site.crt;
    ssl_certificate_key /etc/nginx/tls/site.key;
    ssl_protocols TLSv1.2 TLSv1.3;
}
```
Verify with `openssl s_client -connect localhost:443 -servername shop.local`, `curl -kI https://localhost/`, and `curl -I http://localhost/` (look for 301 and the `Location` header). Self-signed certificates need `-k` in curl. Production uses a CA, for example Let's Encrypt via certbot.

### Logs
`/var/log/nginx/access.log` (every request, with status) and `error.log` (reasons). Always read `error.log` first; the status code alone is ambiguous.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `nginx -t` | test configuration | `nginx -t` |
| `nginx -T` | dump effective config | `nginx -T \| grep -n listen` |
| `systemctl reload nginx` | apply config gracefully | `systemctl reload nginx` |
| `curl -I` / `-v` | inspect headers/handshake | `curl -sI http://localhost/` |
| `ss -ltnp` | who owns a port | `ss -ltnp 'sport = :80'` |
| `namei -l` | permissions on a path | `namei -l /var/www/site/index.html` |
| `openssl x509` | inspect a certificate | `openssl x509 -in c.crt -noout -subject -dates` |
| `openssl s_client` | test a TLS endpoint | `openssl s_client -connect localhost:443` |
| `tail -f` | follow logs | `tail -f /var/log/nginx/error.log` |

## Common failure patterns

- nginx fails to start → config error or port conflict → `nginx -t`, `journalctl -u nginx`, `ss -ltnp`.
- `403 Forbidden` → permissions, missing index, or wrong root → `error.log`, `namei -l`.
- `404` for existing files → wrong `root` vs `alias`, wrong `location` match → `nginx -T`.
- `502 Bad Gateway` → upstream down or wrong address → `error.log`, `curl` the backend directly, backend unit status.
- `504 Gateway Timeout` → slow upstream → timeouts, backend load.
- `413` → body larger than `client_max_body_size` → raise it in the right context.
- TLS errors or browser warnings → wrong cert/key pair, name mismatch, bad protocols → `openssl s_client`.
- Redirect loops → redirect rule on the HTTPS server too, or proxy header confusion → check `curl -IL`.
- Config edited but no effect → forgot reload, or a different server block matched → `nginx -T`, `Host` header in the request.

## Troubleshooting method

1. Reproduce with `curl -v` (and the right `Host` header).
2. Read `/var/log/nginx/error.log` for the exact reason.
3. Run `nginx -t`, and check what is running on the port.
4. Isolate layers: test the backend directly, then through nginx.
5. Verify file permissions along the whole path for static content.
6. Change one thing, `nginx -t`, reload, re-test, and confirm it survives a restart (`systemctl is-enabled`).

## Practice

- `ws02` 403 Forbidden — decode what nginx cannot read
- `ws01` nginx won't start after the migration — get a failing daemon running and keep it that way
- `ws03` 502 Bad Gateway — trace a failing reverse proxy to its upstream
- `ws05` 413 Request Entity Too Large — tune request limits safely
- `ws04` Turn on HTTPS — build a TLS setup with redirect and protocol limits

## Going further

- [nginx beginner's guide](https://nginx.org/en/docs/beginners_guide.html)
- [ngx_http_proxy_module](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
- [ngx_http_ssl_module](https://nginx.org/en/docs/http/ngx_http_ssl_module.html)
- [nginx: debugging and logging](https://nginx.org/en/docs/debugging_log.html)
- [Debian wiki: nginx](https://wiki.debian.org/Nginx)
- [OWASP Transport Layer Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Transport_Layer_Security_Cheat_Sheet.html)
