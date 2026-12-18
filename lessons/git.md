# Git: Recovery, History & Merging

> Why it matters: git is the system of record for code and infrastructure; knowing how to recover lost work, remove leaked secrets and resolve conflicts keeps teams unblocked.

## Concepts

### The model
A commit is a snapshot with a parent pointer. A branch is just a movable pointer to a commit; `HEAD` points to the current branch. Three areas: working tree, index (staging), repository.

```bash
git status
git log --oneline --graph --all
git diff            # unstaged;  git diff --staged
```

### Commits are rarely truly gone: the reflog
`git reset --hard` only moves the branch pointer and rewrites the working tree. The old commits still exist in the object database until garbage collection. The **reflog** records where `HEAD` and each branch pointed over time (kept about 90 days by default).

```bash
git reflog                       # find the commit you were at before
git branch rescue <sha>          # keep it safe first
git reset --hard <sha>           # move the current branch back
```
`git fsck --lost-found` finds dangling commits when the reflog does not help. Reflogs are local: they are never pushed.

### reset, revert, restore
- `reset --soft|--mixed|--hard`: move the branch (and optionally index/working tree). Rewrites history; avoid on shared branches.
- `revert`: new commit that undoes an earlier one; safe on shared history.
- `restore`: bring back file content from index or a commit.

### Merging and conflicts
```bash
git switch main
git merge feature/x
# CONFLICT in file -> edit it, then:
git add file && git commit
git merge --abort            # give up and return to the pre-merge state
```
Conflict markers:
```
<<<<<<< HEAD
your side
=======
their side
>>>>>>> feature/x
```
Remove the markers and keep the correct combined result, not simply one side. Search for leftovers with `grep -rn '<<<<<<<\|>>>>>>>' .` and validate the file (YAML, JSON) afterwards. `git diff --name-only --diff-filter=U` lists unresolved files, and `git status` shows which side changed what.

### Rewriting history to remove a secret
Deleting a file in a new commit leaves it in history. Once a secret has been in a pushed repo, **rotate/revoke it first**; rewriting history is secondary. To purge it from unpushed history you need a tool that rewrites every commit:

```bash
git filter-repo --path .env --invert-paths      # separate tool (python3-git-filter-repo)
git filter-branch --index-filter 'git rm --cached --ignore-unmatch .env' -- --all
```
Plan for: all branches and tags (`-- --all`), old refs kept in `refs/original` and in the reflog (expire the reflog and `git gc --prune=now` to really drop objects), and keeping other content intact. Verify with `git log --all -S'AKIA' --oneline` and `git grep AKIA $(git rev-list --all)`. Afterwards, add the file to `.gitignore`, and collaborators must re-clone or reset since all commit hashes change.

### Useful safety nets
```bash
git stash          # park local changes
git branch backup  # cheap bookmark before risky operations
git commit --amend # fix the last commit (local only)
```
Make a branch or tag before any history-rewriting command; mistakes are then reversible.

## Command toolkit

| command | what it does | example |
|---|---|---|
| `git log` | view history | `git log --oneline --graph --all` |
| `git reflog` | history of pointer moves | `git reflog -n 20` |
| `git reset` | move branch/index/tree | `git reset --hard abc123` |
| `git revert` | undo via new commit | `git revert HEAD` |
| `git merge` | combine branches | `git merge --no-ff feature` |
| `git diff` | compare states | `git diff main..feature` |
| `git log -S` | find commits touching a string | `git log --all -S'secret' --oneline` |
| `git branch` / `tag` | bookmarks | `git branch rescue abc123` |
| `git fsck` | find unreachable objects | `git fsck --lost-found` |
| `git gc` | clean objects | `git reflog expire --expire=now --all && git gc --prune=now` |

## Common failure patterns

- "I lost my commits" after reset/rebase → branch pointer moved → `git reflog`, then branch at the old sha.
- Merge stops with CONFLICT → both sides changed the same lines → `git status`, edit, `git add`, `git commit`.
- Secret deleted but still found → it lives in earlier commits, other refs, or the reflog → `git log --all -S`, check tags and branches.
- Rewritten history still shows old commits → refs under `refs/original`, reflog or other branches keep them → expire and prune.
- Detached HEAD → checked out a commit, not a branch → create a branch from it.
- Push rejected after rewriting → histories diverged → coordinate; use `--force-with-lease` only deliberately.
- Working tree dirty after recovery → untracked/changed files remain → `git status`, `git clean -n`.

## Troubleshooting method

1. Run `git status` and `git log --oneline --graph --all` to see where you are.
2. Before anything risky, create a backup branch or tag.
3. For lost work, read the reflog and recover with a branch.
4. For conflicts, understand both sides' intent, then combine; test the result.
5. For secrets, revoke first; then rewrite all refs, expire reflogs, verify with a search.
6. Confirm the final state: expected commits, clean tree, content unchanged where it should be.

## Practice

- `gt03` Merge conflict in the deploy config — resolve a conflict while keeping both changes
- `gt01` git reset --hard ate my commits — recover work from the reflog
- `gt02` An AWS key was committed — remove a secret from the whole history

## Going further

- [Pro Git book](https://git-scm.com/book/en/v2)
- [git-reflog](https://git-scm.com/docs/git-reflog)
- [git-reset](https://git-scm.com/docs/git-reset)
- [git-merge](https://git-scm.com/docs/git-merge)
- [git-filter-branch (and its warnings)](https://git-scm.com/docs/git-filter-branch)
- [GitHub: removing sensitive data from a repository](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)
