ID=pr01; TOPIC=processes; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Load average through the roof"
DESC="Monitoring says this server is pegged at 100% CPU. The only real workload
is the 'metrics-agent' service, which must keep running.

Task: find what is burning the CPU and stop it, without stopping metrics-agent.

Check: sadcheck"
HINTS=("'top' (press P to sort by CPU) or 'ps aux --sort=-%cpu | head'."
       "The process name looks like a kernel thread. Real kernel threads have no /proc/<pid>/exe and their PPID is 2.")
SOLUTION="ps -eo pid,ppid,%cpu,args --sort=-%cpu | head -3 shows the culprit. It pretends to be a kernel
thread, but kernel threads are children of kthreadd (PPID 2) and appear in [brackets].
Check /proc/<pid>/exe and /proc/<pid>/cmdline, then kill <pid>."
setup() {
  systemd-run --unit=metrics-agent bash -c 'while true; do sleep 5; done' >/dev/null
  setsid bash -c 'exec -a "kworker/2:1H-events" python3 -c "while 1: pass"' >/dev/null 2>&1 </dev/null &
  sleep 0.5
}
check() {
  need "nothing named kworker burning CPU" bash -c '! pgrep -f "[w]hile 1: pass"'
  need "metrics-agent still running" systemctl is-active metrics-agent
}
solve() { pkill -f "while 1: pass"; }
