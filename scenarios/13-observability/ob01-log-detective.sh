ID=ob01; TOPIC=observability; LEVEL=easy; TYPE=do; TIME=10
TITLE="Log detective: when did the 5xx storm hit?"
DESC="The shop's app log is /var/log/shop/app.log. Each line looks like:
  2024-05-14T09:41:07 GET /cart 200 12ms
Customers reported errors. One minute had more 5xx responses (status 500-599)
than any other minute.

Task: write that minute as HH:MM (for example 09:41) to /home/admin/mysolution.

Check: sadcheck"
HINTS=("Cut the timestamp down to the minute and the status code into columns: awk can do both."
       "Filter status 5xx, then count per minute: awk '\$4 ~ /^5/ {print substr(\$1,12,5)}' | sort | uniq -c | sort -rn | head")
SOLUTION="awk '\$4 ~ /^5/ {print substr(\$1,12,5)}' /var/log/shop/app.log | sort | uniq -c | sort -rn | head -3
The top line is the answer. The busiest minute overall and the minute with most 4xx are decoys."
setup() {
  mkdir -p /var/log/shop
  python3 - <<'PY'
import random, datetime
r = random.Random()
base = datetime.datetime(2024, 5, 14, 8, 0, 0)
minutes = list(range(0, 240))
worst = r.choice(minutes[30:210])
busy = r.choice([m for m in minutes if abs(m - worst) > 5])
fourxx = r.choice([m for m in minutes if m not in (worst, busy)])
open("/root/.sad/expected", "w").write((base + datetime.timedelta(minutes=worst)).strftime("%H:%M") + "\n")
lines = []
paths = ["/", "/cart", "/checkout", "/api/items", "/login", "/search"]
for m in minutes:
    n = 25
    s5 = r.choice([0, 0, 1, 1, 2])
    s4 = r.choice([1, 2, 3])
    if m == worst: s5 = 14
    if m == busy: n = 140; s5 = 3
    if m == fourxx: s4 = 40
    for i in range(n):
        t = base + datetime.timedelta(minutes=m, seconds=r.randint(0, 59))
        code = 200
        if i < s5: code = r.choice([500, 502, 503, 504])
        elif i < s5 + s4: code = r.choice([400, 401, 404])
        elif r.random() < 0.1: code = 304
        lines.append((t, "%s GET %s %d %dms" % (t.strftime("%Y-%m-%dT%H:%M:%S"), r.choice(paths), code, r.randint(3, 300))))
lines.sort(key=lambda x: x[0])
open("/var/log/shop/app.log", "w").write("\n".join(l for _, l in lines) + "\n")
PY
  chmod 600 /root/.sad/expected; chmod 644 /var/log/shop/app.log
}
check() { check_answer; }
solve() { cp "$SAD/expected" "$ANSWER"; }
