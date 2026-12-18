ID=ob05; TOPIC=observability; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Make the journal persistent (and bounded)"
DESC="After every reboot the systemd journal is empty: it lives in /run (RAM) only.
Operations want logs to survive reboots, but capped at 50 MB of disk.

Task: with a drop-in under /etc/systemd/journald.conf.d/, set Storage=persistent
and SystemMaxUse=50M. Restart systemd-journald. Journal files must then exist
under /var/log/journal. Do not edit /lib/systemd.

Check: sadcheck"
HINTS=("'man journald.conf'. Drop-ins go in /etc/systemd/journald.conf.d/*.conf under a [Journal] section."
       "Check what is already there: 'systemd-analyze cat-config systemd/journald.conf'. Later files win, so the order of file names matters.")
SOLUTION="An existing drop-in forces Storage=volatile. Override it with a file that sorts later, or edit it:
/etc/systemd/journald.conf.d/90-persistent.conf   ->   [Journal]
                                                       Storage=persistent
                                                       SystemMaxUse=50M
systemctl restart systemd-journald  (journalctl --flush writes /run's journal to /var/log/journal)."
setup() {
  rm -rf /var/log/journal
  mkdir -p /etc/systemd/journald.conf.d
  printf '# cost saving, 2022\n[Journal]\nStorage=volatile\n' > /etc/systemd/journald.conf.d/40-volatile.conf
  systemctl restart systemd-journald; sleep 1
}
effective() { systemd-analyze cat-config systemd/journald.conf 2>/dev/null | sed -n "s/^[[:space:]]*$1=//p" | tail -1; }
check() {
  need "effective Storage=persistent" test "$(effective Storage)" = persistent
  need "effective SystemMaxUse is 50M (or less)" bash -c 'v='"$(effective SystemMaxUse)"'; [[ "$v" =~ ^([0-9]+)M$ ]] && [ "${BASH_REMATCH[1]}" -ge 1 ] && [ "${BASH_REMATCH[1]}" -le 50 ]'
  systemctl restart systemd-journald; sleep 1; journalctl --flush 2>/dev/null
  need "journal files exist under /var/log/journal" bash -c 'ls /var/log/journal/*/*.journal'
}
solve() { printf '[Journal]\nStorage=persistent\nSystemMaxUse=50M\n' > /etc/systemd/journald.conf.d/90-persistent.conf; systemctl restart systemd-journald; sleep 1; }
