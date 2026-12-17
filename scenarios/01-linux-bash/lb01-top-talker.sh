ID=lb01; TOPIC=linux-bash; LEVEL=easy; TYPE=do; TIME=10
TITLE="Top talker: which IP is hammering the web server?"
DESC="The web server is slow and we suspect one client is flooding it.
/home/admin/access.log is an nginx-style access log.

Task: find the IP address that made the MOST requests and write only that IP
to /home/admin/mysolution (one line).

Check: sadcheck"
HINTS=("The client IP is the first field of each line. 'awk {print \$1}' extracts it."
       "The classic pipeline is: extract | sort | uniq -c | sort -rn | head -1")
SOLUTION="Count occurrences of field 1 and take the largest. 'uniq -c' only counts ADJACENT
duplicates, which is why you must 'sort' before it."
setup() {
  python3 - <<'PY'
import random
ips=[f"10.{random.randint(0,255)}.{random.randint(0,255)}.{random.randint(1,254)}" for _ in range(300)]
paths=["/","/login","/api/v1/items","/static/app.js","/health","/admin"]
w=[random.randint(1,40) for _ in ips]; t=random.randrange(len(ips)); w[t]=max(w)+random.randint(3,8)
L=[]
for ip,n in zip(ips,w):
  for _ in range(n):
    L.append(f'{ip} - - [17/Dec/2026:10:{random.randint(0,59):02d}:{random.randint(0,59):02d} +0000] "GET {random.choice(paths)} HTTP/1.1" {random.choice([200,200,404,500,301])} {random.randint(100,9000)} "-" "curl/8.0"')
random.shuffle(L); open("/home/admin/access.log","w").write("\n".join(L)+"\n")
PY
  chown admin: /home/admin/access.log
  expect "$(awk '{print $1}' /home/admin/access.log | sort | uniq -c | sort -rn | head -1 | awk '{print $2}')"
}
check() { check_answer; }
solve() { awk '{print $1}' access.log | sort | uniq -c | sort -rn | head -1 | awk '{print $2}' > mysolution; }
