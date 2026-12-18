# Monitoring with Prometheus

> Why it matters: you find out about outages from graphs and alerts, or from angry customers. Metrics turn "it feels slow" into numbers you can query, alert on and trend.

## Concepts

**Pull model.** Prometheus scrapes HTTP endpoints (usually `/metrics`) on a schedule and stores
the samples in its own time-series database (TSDB). Applications and exporters only expose
current values; they do not know who reads them. A failed scrape is itself data: every target
gets a synthetic series `up` (1 = scraped fine, 0 = failed).

**Targets and jobs.** A *job* is a group of targets doing the same thing; each target is an
`instance` (host:port). `scrape_configs` in `prometheus.yml` defines jobs: targets, `metrics_path`,
`scheme`, `scrape_interval`. `/targets` in the UI and `/api/v1/targets` show health and the last
error. Config is re-read on reload (`SIGHUP` or `/-/reload` if enabled); command-line flags are
read only at start.

**Metric types.** *Counter*: only goes up (resets on restart), e.g. requests served. *Gauge*: goes
up and down, e.g. memory in use. *Histogram/summary*: bucketed observations such as latency.
Counters are useless as raw numbers; you look at how fast they grow.

**Labels.** Key/value pairs that split one metric into many series: `requests_total{path="/a",status="500"}`.
Every distinct label combination is a separate series. Unbounded labels (user IDs, URLs with
IDs) explode cardinality and memory.

**PromQL basics.** Selectors filter by label: `{job="x", status=~"5.."}` (`=~` regex, `!=` negation).
`rate(counter[5m])` gives per-second increase averaged over the window; `increase()` gives the
total. Aggregate with `sum by (label) (...)`, `avg`, `max`, `topk`. Wrap in `sort_desc()` for a ranking.
Always take `rate` first, then `sum`, never the reverse.

**Recording and alerting rules.** Rule files (`rule_files:`) hold groups of rules evaluated every
`evaluation_interval`. A *recording rule* stores an expensive expression as a new series. An
*alerting rule* has an `expr`, an optional `for:` duration, labels and annotations. States:
inactive, pending (true but not yet for the full `for`), firing. Check files with `promtool check rules`.

**Alertmanager.** Prometheus only evaluates and sends alerts. Alertmanager deduplicates, groups,
silences and routes them: a route tree matches labels (e.g. `severity`) and picks a *receiver*
(email, webhook, chat). Timers: `group_wait`, `group_interval`, `repeat_interval`. A receiver with
no integrations is a black hole. Prometheus must list Alertmanager under `alerting:`.

**Exporters.** Processes that translate a system into `/metrics`: node exporter (host CPU, memory,
disk, network), database or proxy exporters, or your own app with a client library.

**Textfile collector.** For batch jobs that cannot be scraped, write `name value` lines to a file
ending in `.prom` in the collector directory; node exporter serves it on the next scrape. Write to a
temp file and `rename` so a half-written file is never read, and keep it readable by the exporter's
user. `node_textfile_scrape_error` flags problems.

**Retention and storage.** The TSDB keeps data for `--storage.tsdb.retention.time` (default 15d)
and/or up to `--storage.tsdb.retention.size`, deleting the oldest blocks first. Disk use grows with
series count x samples x retention. Put the data path on a volume you can size and monitor.

**SLIs and SLOs.** An SLI is a measured ratio such as "good requests / all requests"; an SLO is the
target for it (99.9% over 30 days). Alert on symptoms users feel (errors, latency, saturation)
rather than every internal cause.

## Command toolkit

| Task | Command |
|---|---|
| Target health and last error | `curl -s localhost:9090/api/v1/targets \| jq '.data.activeTargets[] \| {job:.labels.job, health, lastError}'` |
| Run an instant query | `curl -s -G localhost:9090/api/v1/query --data-urlencode 'query=up' \| jq .data.result` |
| Running flags | `curl -s localhost:9090/api/v1/status/flags \| jq .data` |
| Loaded rules / active alerts | `curl -s localhost:9090/api/v1/rules`, `.../api/v1/alerts` |
| Alertmanagers Prometheus talks to | `curl -s localhost:9090/api/v1/alertmanagers` |
| Validate config | `promtool check config FILE`, `promtool check rules FILE` |
| Alertmanager config check | `amtool check-config FILE` |
| Alerts as Alertmanager sees them | `amtool alert query --alertmanager.url=http://localhost:9093` |
| What does the exporter serve? | `curl -s localhost:9100/metrics \| grep PATTERN` |
| Reload config (no flags) | `systemctl reload prometheus` |
| Apply new flags | edit `/etc/default/...`, `systemctl restart ...` |
| Service logs | `journalctl -u prometheus -e` |
| Who listens where | `ss -ltnp` |

## Common failure patterns

- **Target down.** Wrong port, wrong `metrics_path`, `https` vs `http`, firewall, process not running.
  `lastError` says "connection refused" (nobody listening) or "404" (wrong path).
- **No data at all for a metric.** The job was never added, or relabeling dropped it; or the series
  is stale (target gone) and only appears in the last 5 minutes of the query window.
- **Config edit ignored.** File not reloaded, YAML indentation error (reload fails, old config keeps
  running), or flags changed but only a reload was done.
- **Rate on the wrong thing.** Summing counters before `rate`, using lifetime totals, or a window
  shorter than twice the scrape interval gives nonsense or empty results.
- **Alert never fires.** Expression selects nothing (label typo), `for:` longer than the problem
  lasts, rule file not matched by `rule_files`, or file is valid YAML but a wrong rules schema.
- **Alert fires but nobody hears.** Prometheus `alerting:` section missing or wrong; Alertmanager
  route picks an empty receiver; receiver URL wrong; resend/group timers still counting down.
- **Textfile metric missing.** File not ending in `.prom`, unreadable by the exporter user, bad
  syntax, or written outside the directory the collector actually reads.
- **Disk full.** Unbounded retention, a cardinality explosion, or data sharing a disk with the OS.

## Troubleshooting method

1. Start at the edge: is the process running and listening (`systemctl`, `ss`)? Does `curl` on the
   metrics URL return samples?
2. Ask Prometheus, not the config file: `/api/v1/targets`, `/status/flags`, `/rules`, `/alerts`.
3. Validate before you apply: `promtool` and `amtool`, then reload, then check the reload succeeded.
4. Follow the data hop by hop: exporter, scrape, TSDB, rule, Prometheus, Alertmanager, receiver.
   Fix one hop and re-test; faults often come in pairs.
5. Remember delays: scrape interval, evaluation interval, `for:`, `group_wait`, resend delay. Wait a
   few cycles before concluding a fix did not work, but time-box it.
6. Test an alert by causing the real condition, not by editing the query until it passes.

## Practice

Run `./sad start pm01` (and pm02 to pm06) on the host. They cover:

- pm01: a scrape target that will not come up
- pm02: answering a question with PromQL
- pm03: writing alerting rules
- pm04: a broken alert delivery chain
- pm05: exporting a batch-job metric
- pm06: keeping the TSDB within its disk

## Going further

- Prometheus documentation: https://prometheus.io/docs/ (start with Querying basics and Alerting rules)
- Alertmanager configuration reference: https://prometheus.io/docs/alerting/latest/configuration/
- Google SRE Book, chapter 6 "Monitoring Distributed Systems": https://sre.google/sre-book/monitoring-distributed-systems/
- Node exporter textfile collector guide: https://github.com/prometheus/node_exporter#textfile-collector
