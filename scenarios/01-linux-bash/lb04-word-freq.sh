ID=lb04; TOPIC=linux-bash; LEVEL=medium; TYPE=do; TIME=15
TITLE="Word histogram: the third most common word"
DESC="/home/admin/book.txt is a long text with mixed case and punctuation.

Task: find the THIRD most frequent word. Words are case-insensitive and made of
letters only (split on anything that is not a letter). Write it in lowercase to
/home/admin/mysolution.

Check: sadcheck"
HINTS=("'tr -cs A-Za-z \"\\n\"' turns every run of non-letters into a newline: one word per line."
       "Lowercase with tr A-Z a-z, then sort | uniq -c | sort -rn and look at line 3.")
SOLUTION="tr -cs 'A-Za-z' '\\n' < book.txt | tr 'A-Z' 'a-z' | grep -v '^\$' | sort | uniq -c | sort -rn | sed -n 3p"
setup() {
  python3 - <<'PY'
import random
vocab=["server","deploy","kernel","socket","cluster","pipeline","latency","packet","daemon","logfile",
       "rollback","replica","quorum","cache","shard","ingress","sidecar","bucket","runner","artifact"]
top=random.sample(vocab,4); rest=[w for w in vocab if w not in top]
counts={top[0]:400,top[1]:350,top[2]:300,top[3]:250}
for w in rest: counts[w]=random.randint(50,200)
words=[w for w,c in counts.items() for _ in range(c)]; random.shuffle(words)
out=[]
for i,w in enumerate(words):
    w=w.upper() if random.random()<.1 else (w.capitalize() if random.random()<.2 else w)
    out.append(w+random.choice(["","",",",".","!","--",";","?"]))
    if i%12==11: out.append("\n")
open("/home/admin/book.txt","w").write(" ".join(out))
open("/root/.sad/expected","w").write(top[2]+"\n")
PY
  chown admin: /home/admin/book.txt
}
check() { check_answer; }
solve() { tr -cs 'A-Za-z' '\n' < book.txt | tr 'A-Z' 'a-z' | grep -v '^$' | sort | uniq -c | sort -rn | sed -n 3p | awk '{print $2}' > mysolution; }
