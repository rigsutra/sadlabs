# Security

## The practice container is privileged

`./sad start` runs the practice server with `docker run --privileged`. systemd as PID 1, loop-mounted
disks and iptables need it. A privileged container has broad access to the Docker host (on Docker
Desktop, that's the Linux VM). So:

- Only run scenarios from this repository, or ones you have read.
- Don't run SadLabs on production hosts.
- The progress dashboard (`./sad ui`) listens on 127.0.0.1 only and accepts actions only for known
  scenario IDs.

Scenarios in the `security` topic contain harmless *simulations* of malware behaviour (fake miners,
persistence, beacons to 127.0.0.1). They don't contact the internet and contain no real malicious code.

## Reporting a vulnerability

Please use GitHub's private vulnerability reporting (Security tab → "Report a vulnerability")
rather than a public issue.
