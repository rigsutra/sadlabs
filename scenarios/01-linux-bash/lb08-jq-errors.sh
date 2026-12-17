ID=lb08; TOPIC=linux-bash; LEVEL=medium; TYPE=do; TIME=15
TITLE="JSON logs: how many users hit a server error?"
DESC="Our app writes structured logs: /var/log/app/events.jsonl (one JSON object
per line, fields: ts, user, method, path, status, ms).

Task: how many DISTINCT users received at least one 5xx response (500-599)?
Write the number to /home/admin/mysolution.

Check: sadcheck"
HINTS=("jq processes one JSON object per line: jq -r 'select(.status >= 500) | .user'"
       "Watch out: some status values are strings, not numbers. 'tonumber' helps.")
SOLUTION="jq -r 'select((.status|tonumber) >= 500 and (.status|tonumber) < 600) | .user' /var/log/app/events.jsonl | sort -u | wc -l"
setup() {
  mkdir -p /var/log/app
  python3 - <<'PY'
import json, random
users=[f"u{random.randint(1000,9999)}" for _ in range(400)]
hit=set(); L=[]
for i in range(8000):
    u=random.choice(users); st=random.choice([200]*30+[201,204,301,304,400,401,403,404,499,500,502,503,504,600])
    if 500<=st<600: hit.add(u)
    st_out=str(st) if random.random()<.15 else st
    L.append(json.dumps({"ts":1797500000+i,"user":u,"method":random.choice(["GET","POST"]),"path":"/api/x","status":st_out,"ms":random.randint(1,900)}))
open("/var/log/app/events.jsonl","w").write("\n".join(L)+"\n")
open("/root/.sad/expected","w").write(f"{len(hit)}\n")
PY
  chmod 644 /var/log/app/events.jsonl
}
check() { check_answer; }
solve() { jq -r 'select((.status|tonumber) >= 500 and (.status|tonumber) < 600) | .user' /var/log/app/events.jsonl | sort -u | wc -l > mysolution; }
