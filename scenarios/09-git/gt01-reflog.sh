ID=gt01; TOPIC=git; LEVEL=medium; TYPE=fix; TIME=15
TITLE="git reset --hard ate my commits"
DESC="In /home/admin/infra (a Terraform repo, never pushed), a teammate ran
'git reset --hard HEAD~3' to 'clean up'. That wiped out the commit
'add network module' and two commits after it.

Task: restore the branch 'main' so it again contains all the lost commits
(including network.tf), with a clean working tree.

Check: sadcheck"
HINTS=("Commits aren't deleted right away. git keeps a log of where HEAD has been: git reflog")
SOLUTION="git reflog   # find the line before 'reset: moving to HEAD~3'
git reset --hard HEAD@{1}   (or the commit hash)
The reflog is local and expires (default 90 days), so recovery only works on the machine where it happened."
setup() {
  sudo -u admin bash -c '
    set -e; git config --global user.name Admin; git config --global user.email admin@example.com
    git config --global init.defaultBranch main
    mkdir -p ~/infra && cd ~/infra && git init -q
    echo "provider \"aws\" { region = \"eu-west-1\" }" > main.tf; git add .; git commit -qm "initial provider"
    echo "variable \"env\" {}" > variables.tf; git add .; git commit -qm "add variables"
    echo "module \"vpc\" { cidr = \"10.0.0.0/16\" }" > network.tf; git add .; git commit -qm "add network module"
    echo "output \"vpc_id\" {}" > outputs.tf; git add .; git commit -qm "add outputs"
    echo "terraform { backend \"s3\" {} }" > backend.tf; git add .; git commit -qm "configure s3 backend"
    git rev-parse HEAD > /tmp/.head; git reset -q --hard HEAD~3'
  mv /tmp/.head /root/.sad/head
}
check() {
  cd /home/admin/infra || return
  need "main contains the original last commit" sudo -u admin git merge-base --is-ancestor "$(cat /root/.sad/head)" main
  need "network.tf in main" sudo -u admin git cat-file -e main:network.tf
  need "working tree clean" bash -c '[ -z "$(sudo -u admin git status --porcelain)" ]'
}
solve() { sudo -u admin git -C /home/admin/infra reset -q --hard 'HEAD@{1}'; }
