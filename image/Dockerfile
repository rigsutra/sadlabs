# SadLabs base image: a "real-ish" Debian server with systemd as PID 1.
FROM debian:12

ENV DEBIAN_FRONTEND=noninteractive container=docker

RUN apt-get update && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus sudo locales ca-certificates \
      vim nano less man-db file tree bc jq gawk sed grep coreutils findutils \
      procps psmisc lsof strace htop sysstat \
      iproute2 iputils-ping net-tools dnsutils curl wget netcat-openbsd iptables tcpdump \
      openssh-server openssh-client \
      cron logrotate rsyslog \
      nginx python3 python3-venv \
      git sqlite3 redis-server \
      e2fsprogs acl attr util-linux xz-utils zip unzip rsync openssl \
      docker.io docker-compose busybox-static postgresql haproxy ansible-core \
      prometheus prometheus-node-exporter prometheus-alertmanager dnsmasq-base fail2ban \
 && apt-get clean && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen && locale-gen

# Trim systemd units that don't make sense in a container
RUN systemctl mask systemd-udevd.service systemd-udevd-kernel.socket systemd-udevd-control.socket \
      systemd-modules-load.service sys-kernel-debug.mount sys-kernel-tracing.mount \
      systemd-remount-fs.service getty.target console-getty.service \
 && systemctl set-default multi-user.target \
 && for u in nginx redis-server ssh docker docker.socket containerd postgresql haproxy prometheus \
      prometheus-node-exporter prometheus-alertmanager fail2ban; do systemctl disable $u >/dev/null 2>&1; done; true

# The learner account (like a cloud VM's default user)
RUN useradd -m -s /bin/bash admin \
 && echo 'admin ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/admin && chmod 440 /etc/sudoers.d/admin \
 && echo 'ALL ALL=(root) NOPASSWD: /usr/local/bin/sadcheck' > /etc/sudoers.d/sadcheck && chmod 440 /etc/sudoers.d/sadcheck \
 && mkdir -p /root/.sad && chmod 700 /root/.sad

COPY lib.sh /usr/local/lib/sadlab.sh
COPY motd /etc/motd
COPY sadcheck /usr/local/bin/sadcheck
RUN chmod 755 /usr/local/bin/sadcheck && chmod 644 /usr/local/lib/sadlab.sh

STOPSIGNAL SIGRTMIN+3
CMD ["/lib/systemd/systemd"]
