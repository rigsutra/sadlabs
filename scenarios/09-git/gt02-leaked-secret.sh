ID=gt02; TOPIC=git; LEVEL=hard; TYPE=fix; TIME=25
TITLE="An AWS key was committed"
DESC="In /home/admin/webapp, someone committed a .env file with an AWS access key
two commits ago. Removing it in a later commit is not enough: it is still in
history. The repo hasn't been pushed yet, so history can be rewritten.

Task: rewrite history so that NO commit reachable from any branch or tag contains
the string 'AKIA'. Keep all other changes: the final app.py must be unchanged and
the commit count on main must stay the same.

Check: sadcheck"
HINTS=("Find where it is: git log --all -p -S AKIA"
       "git filter-branch --index-filter 'git rm --cached --ignore-unmatch .env' -- --all  (or git-filter-repo). filter-branch leaves backups in refs/original/: those still reference the secret!")
SOLUTION="git filter-branch --index-filter 'git rm -q --cached --ignore-unmatch .env' -- --all
git for-each-ref --format='%(refname)' refs/original | xargs -n1 git update-ref -d
(optionally: git reflog expire --expire=now --all && git gc --prune=now)
In real life, ROTATE THE KEY FIRST: once pushed, assume it is compromised."
setup() {
  sudo -u admin bash -c '
    set -e; git config --global user.name Admin; git config --global user.email admin@example.com
    git config --global init.defaultBranch main
    mkdir -p ~/webapp && cd ~/webapp && git init -q
    printf "print(\"v1\")\n" > app.py; git add .; git commit -qm "initial app"
    printf "AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE\nAWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG\n" > .env; printf "print(\"v2\")\n" > app.py
    git add .; git commit -qm "app v2 with config"
    printf "print(\"v3\")\n" > app.py; git add .; git commit -qm "app v3"
    git rm -q .env; echo ".env" > .gitignore; git add .; git commit -qm "remove env file"
    git tag v1.0; git branch release'
  (cd /home/admin/webapp && md5sum app.py > /root/.sad/app.md5 && git -c safe.directory=* rev-list --count main > /root/.sad/count)
}
check() {
  cd /home/admin/webapp || return
  need "no reachable commit contains AKIA" bash -c '[ -z "$(git -c safe.directory=* rev-list --all | xargs -r git -c safe.directory=* grep -l AKIA 2>/dev/null)" ]'
  need "app.py unchanged" md5sum -c --quiet /root/.sad/app.md5
  need "same number of commits on main" bash -c '[ "$(git -c safe.directory=* rev-list --count main)" = "$(cat /root/.sad/count)" ]'
}
solve() {
  sudo -u admin bash -c 'cd ~/webapp && FILTER_BRANCH_SQUELCH_WARNING=1 git filter-branch -f --index-filter "git rm -q --cached --ignore-unmatch .env" --tag-name-filter cat -- --all >/dev/null 2>&1
    git for-each-ref --format="%(refname)" refs/original | xargs -rn1 git update-ref -d'
}
