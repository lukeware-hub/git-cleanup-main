---
name: git-cleanup-main
description: Use when the user asks to clean up the local git repository, delete local branches, tags or worktrees, sync main, leave only main, "limpar repositório", "limpar branches", "limpar worktrees", "deixar só a main", or tidy the local git state after merging, even if they do not name this skill.
---

# Git cleanup: only `main` left locally, everything else saved on the remote

**Goal:** the local repository ends with only the default branch (`main`), up to date with `origin`. No local branches, no local tags, no extra worktrees, no stashes. Every piece of work that is not in `main` is first saved as a **remote** branch, with the user's approval. Nothing is lost silently.

**Hard rules (no exceptions):**
- Never delete a remote branch or remote tag. The cleanup is local only.
- Never `git push --force`, `git reset --hard`, `git clean -fdx` or a bulk delete.
- Delete a local item only after its work is in `main`, or its backup push is confirmed with `git ls-remote`, or the user approved discarding it by name.
- If anything cannot be saved (no push access, push failed), keep it locally and report it. Do not force the end state.
- Run git commands in Bash (Git Bash on Windows). In PowerShell, `stash@{0}` must be quoted.
- Talk to the user in the session's language.
- Every question uses AskUserQuestion, multiple choice, 2 to 4 options. Each option is short, plain and about this repository: name the branch, worktree, tag or stash it concerns, never a generic phrase.
- The first option is always the recommended one: its label ends with "(Recommended)" and its description gives the reason in one plain sentence.
- Before asking, read what is missing: the inventory output, the repository state and the project's code or docs. Ask only if real doubt remains after that.

## 1. Inventory (read-only)

Run the bundled script from the repository root:

```bash
bash <this-skill-dir>/scripts/inventory.sh .
```

It fetches `origin` (no tags), finds the default branch, and classifies everything:

| Item | State | Meaning |
| --- | --- | --- |
| Branch | `IN_MAIN` | All its changes are in `main` (also detects squash and cherry-pick). Delete without asking. |
| Branch | `ON_REMOTE origin/x` | Not in `main`, but its remote branch already has every commit. The remote branch is the backup. Delete locally without a new backup. |
| Branch | `AHEAD_OF_REMOTE origin/x +n` | Its remote branch exists but lacks `n` commits. Needs a backup. |
| Branch | `ONLY_LOCAL` | Exists only here. Needs a backup. |
| Branch | `MAIN_HAS_LOCAL_COMMITS +n` | Local `main` has commits not in `origin/main`. Needs a backup. |
| Worktree | `uncommitted-files>0` | Uncommitted or new files. Needs a backup. |
| Worktree | `head NOT_IN_MAIN` | Detached with commits not in `main`. Needs a backup. |
| Worktree | `ignored-to-review` | Ignored files (for example `.env`) that are deleted with the worktree and never go to the remote. Ask. |
| Worktree | `rebuildable-ignored` | Build and dependency folders (for example `node_modules`). Deleted with the worktree without asking; list them in the summary. |
| Worktree | `LOCKED`, `HAS_SUBMODULES`, `MISSING` | Removal needs `--force` (ask first) or only `git worktree prune`. |
| Stash | any | Needs a backup. |
| Tag | `LOCAL_ONLY`, `DIFFERENT_ON_REMOTE` | Ask whether to push it (a different one is pushed under a new name, never over the remote tag). |
| Tag | `SAME_ON_REMOTE` | Delete locally without asking. |

If the script prints `ERROR`, stop and report it. If the default branch is not `main`, tell the user and use that branch wherever this skill says `main`.

Check push access before planning any backup: on GitHub run `gh repo view --json viewerPermission` (needs `WRITE`, `MAINTAIN` or `ADMIN`); otherwise `git ls-remote origin` succeeding is enough to try. Without push access, nothing that needs a backup is deleted.

Show the user a short table of what was found, grouped as "already in main", "already on the remote", "needs a decision". Change nothing before this.

## 2. One decision per item that needs a backup

For each item, ask (one question per item, several items per AskUserQuestion call is fine):

- **Save to the remote and clean (Recommended)**: the work stays safe on the remote and the local copy goes away.
- **Discard**: say plainly what is lost (commits, files) and that it cannot be recovered from the remote.
- **Keep locally and stop for this item**: it stays; the end state will not be "only main".

Then ask the backup name for the saved items. Suggest `backup/<branch>-<YYYYMMDD>` as the recommended option (for a detached head or a stash use a short description instead of `<branch>`); the user can type another name. Before pushing, check the name is free: `git ls-remote --heads origin <name>` must print nothing, otherwise ask for another name.

How to save each kind (the original branch never changes):

| Kind | Commands |
| --- | --- |
| Branch `ONLY_LOCAL` or `MAIN_HAS_LOCAL_COMMITS` | `git push origin <branch>:refs/heads/<name>` |
| Branch `AHEAD_OF_REMOTE` | Offer two options: push to its own remote branch (recommended when it is the user's own branch) or a new backup name. Push to its own branch only when `git rev-list --count <branch>..origin/<branch>` prints `0`, with a plain `git push origin <branch>`; otherwise use a new backup name. |
| Detached head with commits | `git push origin <sha>:refs/heads/<name>` |
| Worktree with uncommitted files | In that worktree: `git switch -c <name>` (the changes move along), `git add -A`, `git commit -m "Backup of uncommitted work from <path>"`, `git push origin <name>`. If the branch also had unpushed commits, they go in the same backup. |
| Stash | `git worktree add --detach <tmp> <stash>^1`, then in `<tmp>`: `git stash apply --index <stash>` (run from `<tmp>`), `git add -A`, `git commit -m "Backup of <stash message>"`, `git push origin HEAD:refs/heads/<name>`, then `git worktree remove <tmp>`. Never push the stash commit itself: its new files live in a hidden third parent and would be lost. |
| Tag | `git push origin <tag>`; for `DIFFERENT_ON_REMOTE`: `git push origin refs/tags/<tag>:refs/tags/<new-name>` |

After each push, confirm with `git ls-remote origin <ref>` that the remote has the same commit. If not, mark the item as "kept: backup failed" and do not delete it.

Ignored files listed under `ignored-to-review`: show them per worktree and ask whether they can be deleted. Never commit or push them (they often hold secrets). If the user says no, keep that worktree and report it.

## 3. Optional: join everything into one remote branch

Candidates are every remote branch that now holds code not in `main`: the new backups, the branches pushed to their own remote branch, and the `ON_REMOTE` branches. Tags are not candidates.

If there are two or more, say it plainly, for example: "I noticed there are changes in branch X and branch Y that are not in main." Then ask whether to join them into one remote branch (recommended only when the items belong to the same piece of work; otherwise recommend keeping them separate). If yes, ask which ones go in (multiple choice, all selected by default).

Then:
1. Ask the name, suggesting `backup/uniao-<YYYYMMDD>`; check it is free.
2. `git fetch origin --no-tags` (a push does not create the local `origin/<name>` refs), then `git worktree add --detach <tmp> origin/main`, and in `<tmp>` merge each chosen ref: `git merge --no-ff origin/<name> -m "Join <name>"`.
3. On a conflict, read both sides. When the sides add different lines and keeping both is clearly right, keep both. When they change the same line in different ways, ask with the options "keep the version from <X>", "keep the version from <Y>", "stop the join" (never glue both versions together). List every conflict and how it was solved.
4. If the project has tests or a build command, ask before running them: all tests, only the ones for the changed files, or none. Without any, say so and skip the question. Report the real result; with none, say it was not validated.
5. `git push origin HEAD:refs/heads/<name>`, confirm with `git ls-remote`, then `git worktree remove <tmp>`.

Nothing from this step stays local.

## 4. Local cleanup

Run in this order, from the main worktree:

1. Remove every other worktree: `git worktree remove <path>`. A worktree whose work was discarded with approval, or that is locked, needs `--force` (twice for locked): use it only for those, after approval. Then `git worktree prune`.
2. `git switch main`. If the main worktree has uncommitted files that were not handled in step 2, stop and report.
3. Update `main`: if it had local commits (now saved or discarded with approval), `git reset --keep origin/main`; otherwise `git pull --ff-only --no-tags`. Confirm `git rev-parse main origin/main` prints the same hash twice.
4. Delete every local branch except `main`: `git branch -D <branch>`, only for branches that are `IN_MAIN`, `ON_REMOTE`, saved and confirmed, or discarded with approval. This includes the local backup branches created in step 2 for dirty worktrees (already pushed and confirmed).
5. Delete every local tag: `git tag -d <tag>`, only for `SAME_ON_REMOTE`, pushed and confirmed, or discarded with approval.
6. `git stash clear`, only if every stash was saved and confirmed or discarded with approval; otherwise drop the handled ones one by one with `git stash drop`, highest index first.
7. Ask whether to stop fetching tags in this repository (recommended: otherwise the next `git fetch` brings every remote tag back): `git config remote.origin.tagOpt --no-tags`.
8. `git remote prune origin`, then `git gc`.
9. Check: `git worktree list` (one line), `git branch` (only `main`), `git tag` (empty), `git stash list` (empty), `git status` (clean).

## 5. Final summary

Write it in the session's language, in plain words, with these blocks in this order (skip a block that is empty, except "Final state"):

```
Final state
  Local repository has only `main`, equal to origin/main (abc1234).   <- or what was kept and why

Saved on the remote
  feat-x            -> backup/feat-x-20261201
  worktree wt-dirty -> backup/wip-20261201 (2 uncommitted files)
  feature-pushed    -> already on origin/feature-pushed (no copy needed)

Joined branch
  backup/uniao-20261201 = feat-x + feat-y, 1 conflict in app.txt (you chose the version from feat-x), tests: not run

Deleted locally
  6 branches, 3 worktrees, 2 tags, 1 stash   <- count only the user's items, not temporary ones
  Rebuildable folders removed with the worktrees: node_modules in wt-dirty

Discarded with your approval
  .env in wt-dirty

Pending
  nothing   <- or each item kept, with the reason and what the user can do

Safety net: deleted local commits stay in the local reflog for about 90 days.
```

Links: when `origin` is on GitHub, show each saved branch as `https://github.com/<owner>/<repo>/tree/<name>`.

## Common mistakes

| Mistake | Why it is wrong |
| --- | --- |
| Keeping unmerged branches locally "for safety" | The goal is only `main` locally; safety comes from the remote backup. |
| Treating a squash-merged branch as unmerged | `git cherry` misses multi-commit squashes; trust the script's `IN_MAIN`. |
| Pushing a stash commit as a branch | Its new files are lost; rebuild it as a normal commit. |
| Committing the user's dirty work on their own branch | Use a new backup branch; the user's branch must not change. |
| Deleting after a push without checking | Confirm with `git ls-remote` first. |
| Deleting remote branches that look old | Never; the cleanup is local only. |
| Asking about items already in `main` or already on the remote | Ask only about items that need a decision. |
