ID=lb03; TOPIC=linux-bash; LEVEL=easy; TYPE=do; TIME=10
TITLE="Quick math: average score of one team"
DESC="/home/admin/scores.csv has columns: id,name,team,score

Task: compute the average 'score' of rows where team is exactly 'platform'.
Truncate (do NOT round) to two decimals, e.g. 71.4789 -> 71.47.
Write the number to /home/admin/mysolution.

Check: sadcheck"
HINTS=("awk -F, lets you split on commas. Skip the header row (NR>1)."
       "Truncation: int(x*100)/100, then printf \"%.2f\".")
SOLUTION="awk -F, 'NR>1 && \$3==\"platform\" {s+=\$4; n++} END {printf \"%.2f\\n\", int(s*100/n)/100}' scores.csv
Watch for 'platform-ops' style near-matches: compare the whole field, not a regex."
setup() {
  python3 - <<'PY'
import random
from fractions import Fraction
teams=["platform","platform-ops","data","web","sre"]
rows=[]; s=0; n=0
for i in range(1,1201):
    t=random.choice(teams); sc=random.randint(20,100)
    rows.append(f"{i},user{i},{t},{sc}")
    if t=="platform": s+=sc; n+=1
open("/home/admin/scores.csv","w").write("id,name,team,score\n"+"\n".join(rows)+"\n")
v=(Fraction(s*100,n).__floor__())
open("/root/.sad/expected","w").write(f"{v//100}.{v%100:02d}\n")
PY
  chown admin: /home/admin/scores.csv; chmod 600 /root/.sad/expected
}
check() { check_answer; }
solve() { awk -F, 'NR>1 && $3=="platform" {s+=$4; n++} END {printf "%.2f\n", int(s*100/n)/100}' scores.csv > mysolution; }
