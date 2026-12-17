ID=gt03; TOPIC=git; LEVEL=easy; TYPE=fix; TIME=10
TITLE="Merge conflict in the deploy config"
DESC="In /home/admin/deploy, branch 'feature/replicas' must be merged into 'main'.
Both changed deploy.yaml: main bumped the image tag, the feature branch raised
the replica count.

Task: merge feature/replicas into main, keeping BOTH changes
(image: shop:2.4.0 AND replicas: 5). Commit the merge.

Check: sadcheck"
HINTS=("git merge feature/replicas, then edit the file between <<<<<<< and >>>>>>> markers. git add, git commit.")
SOLUTION="git checkout main; git merge feature/replicas; edit deploy.yaml to keep image: shop:2.4.0 and replicas: 5;
git add deploy.yaml; git commit --no-edit.  'git diff' and 'git log --graph --oneline' help you check."
setup() {
  sudo -u admin bash -c '
    set -e; git config --global user.name Admin; git config --global user.email admin@example.com
    git config --global init.defaultBranch main
    mkdir -p ~/deploy && cd ~/deploy && git init -q
    printf "app: shop\nimage: shop:2.3.0\nreplicas: 2\nport: 8080\n" > deploy.yaml; git add .; git commit -qm "initial"
    git checkout -qb feature/replicas; sed -i "s/^image: .*/image: shop:2.3.0\nreplicas: 5/;/^replicas: 2/d" deploy.yaml; git commit -qam "scale to 5"
    git checkout -q main; sed -i "s/^image: .*/image: shop:2.4.0/;s/^replicas: 2/replicas: 2 # TODO autoscale/" deploy.yaml; git commit -qam "bump image to 2.4.0"'
}
check() {
  cd /home/admin/deploy || return
  local g="git -c safe.directory=*"
  need "main contains feature/replicas" $g merge-base --is-ancestor feature/replicas main
  need "image is shop:2.4.0" bash -c "$g show main:deploy.yaml | grep -qx 'image: shop:2.4.0'"
  need "replicas is 5" bash -c "$g show main:deploy.yaml | grep -qE '^replicas: 5( |\$)'"
  need "no conflict markers" bash -c "! $g show main:deploy.yaml | grep -qE '^(<<<<<<<|=======|>>>>>>>)'"
  need "no merge in progress" bash -c '[ ! -f .git/MERGE_HEAD ]'
}
solve() { sudo -u admin bash -c 'cd ~/deploy && git merge -q feature/replicas >/dev/null 2>&1; printf "app: shop\nimage: shop:2.4.0\nreplicas: 5\nport: 8080\n" > deploy.yaml; git add deploy.yaml; git commit -q --no-edit'; }
