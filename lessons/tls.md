# TLS and Certificates

> Expired, mismatched or incompletely chained certificates are among the most common causes of avoidable outages, and they are easy to diagnose once you know what to look at.

## Concepts

**What a certificate is.** An X.509 certificate binds a public key to an identity (names in the Subject and, more importantly, the Subject Alternative Name list), signed by an issuer. The private key never leaves the server; the certificate is public.

**Key pairs.** A certificate and its private key are a matched pair: they share the same public key. "key values mismatch" means nginx was given a certificate and a key that are not a pair. You can prove a match by comparing the public key derived from each.

**Validity window.** Every certificate has `notBefore` and `notAfter`. A certificate is only usable inside that window, so wrong system clocks, certificates issued for the future, and plain expiry all look like trust failures.

**SAN, not CN.** Modern clients match the hostname against the Subject Alternative Name extension and ignore the Common Name. A certificate without `DNS:yourhost` fails verification even if the CN looks right.

**Chain of trust.** Clients trust a small set of root CAs. A server certificate is normally signed by an intermediate CA, which is signed by a root. To verify, the client needs every link from the leaf up to a root it trusts. The server must send the leaf plus all intermediates; the root is already in the client's trust store and should not be sent. A browser may silently fetch a missing intermediate, command-line clients usually do not, so "works in Chrome, fails in curl" is the classic incomplete-chain symptom.

**Self-signed and private CAs.** A self-signed certificate is its own issuer. A private CA is the better pattern for internal services: create one root, distribute only the root to clients, and issue any number of server certificates from it. Trusting one CA certificate once is easier and safer than clicking through many warnings.

**System trust store (Debian).** Extra CA certificates go to `/usr/local/share/ca-certificates/` as `*.crt` files; `update-ca-certificates` rebuilds `/etc/ssl/certs/ca-certificates.crt`, which curl and most libraries use.

**Reload semantics.** nginx reads certificate files at start or reload only. Replacing the files without a reload changes nothing for clients.

## Command toolkit

| Task | Command |
|------|---------|
| Show subject, issuer, dates | `openssl x509 -in c.pem -noout -subject -issuer -dates` |
| Show SANs | `openssl x509 -in c.pem -noout -ext subjectAltName` |
| Will it expire within N seconds? | `openssl x509 -in c.pem -noout -checkend 86400` |
| Public key fingerprint of a cert | `openssl x509 -in c.pem -noout -pubkey \| sha256sum` |
| Public key fingerprint of a key | `openssl pkey -in k.pem -pubout \| sha256sum` |
| Inspect what a server sends | `openssl s_client -connect host:443 -servername host -showcerts </dev/null` |
| Verify against a CA file | `openssl verify -CAfile root.pem -untrusted inter.pem leaf.pem` |
| Self-signed cert in one line | `openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj /CN=host -addext subjectAltName=DNS:host -keyout k -out c` |
| Make a CSR | `openssl req -new -key k.pem -subj /CN=host -out host.csr` |
| Sign a CSR with your CA | `openssl x509 -req -in host.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile ext.cnf -out host.crt` |
| Test with a given trust anchor | `curl --cacert root.pem https://host/` |
| Trust a CA system-wide | copy to `/usr/local/share/ca-certificates/x.crt`, then `update-ca-certificates` |
| Check nginx config, apply it | `nginx -t && systemctl reload nginx` |

## Common failure patterns

| Symptom | Likely cause |
|---------|--------------|
| `certificate has expired` / `notAfter` in the past | Renewal job failed or nobody replaced the certificate; also check the system clock |
| `certificate is not yet valid` | notBefore in the future, or the client clock is behind |
| `unable to get local issuer certificate` | Server omitted the intermediate, or the client does not trust the root |
| Works in the browser, fails in curl or a script | Incomplete chain (the browser fetched the intermediate on its own) |
| nginx fails with `key values mismatch` | Certificate and key are not a pair, often after renewal or a tidy-up |
| `hostname mismatch` / `no alternative certificate subject name matches` | No SAN for the name used; CN alone is ignored |
| `self signed certificate` | Peer presented a certificate that is its own issuer and not in your trust store |
| New certificate in place, clients still see the old one | nginx not reloaded, or a different server block answers that name or port |
| `PEM routines: no start line` | Wrong file type, a chain file in key position, or garbage in the file |

## Working method

1. Reproduce the symptom from the client side first (`curl -v`, `openssl s_client`) before touching config.
2. Read the exact error text; each failure above has a distinctive message.
3. Inspect the object itself (certificate, key, chain) rather than trusting file names or comments.
4. Change one thing, then `nginx -t` and reload; retest with the same client command.
5. Keep private keys at mode 600 and out of version control and logs.
6. Automate renewal and add an expiry alert at least 14 days ahead.
7. Keep a note of where each certificate and key lives and which service reads it.
8. After the fix, verify from a clean client that has only the intended trust anchors.
9. Prefer short-lived certificates with automated issuance over long-lived manual ones.
10. Test the full path (DNS name, port, SNI) not only the file contents.

## Practice

1. `tl01`: Serve a fresh certificate after the old one expired.
2. `tl04`: Audit a directory of certificates and find the next to expire.
3. `tl02`: Make a site verifiable by clients that only trust the root.
4. `tl03`: Bring nginx back up by pairing a certificate with its key.
5. `tl05`: Build a private CA and make the system trust it.

## Going further

- OpenSSL manual pages: https://www.openssl.org/docs/manmaster/man1/
- nginx HTTPS configuration: https://nginx.org/en/docs/http/configuring_https_servers.html
- Mozilla server-side TLS guidelines and config generator: https://wiki.mozilla.org/Security/Server_Side_TLS
- RFC 5280 (X.509 profile): https://www.rfc-editor.org/rfc/rfc5280
- Debian `update-ca-certificates`: https://manpages.debian.org/bookworm/ca-certificates/update-ca-certificates.8.en.html
- Let's Encrypt documentation (automated issuance): https://letsencrypt.org/docs/
