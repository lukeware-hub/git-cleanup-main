# git-cleanup-main

Claude Code plugin with one skill, `git-cleanup-main`: it cleans your **local** git repository down to one up-to-date `main` branch, without losing any work.

Everything that is not in `main` (branches, worktrees, uncommitted files, stashes, tags) is first **saved as a branch on the remote**, with your approval, and only then removed locally. Remote branches are never deleted.

Current version: **1.0.0**. See [CHANGELOG.md](CHANGELOG.md).

## What you get at the end

- Local repository: only `main`, equal to `origin/main`. No other local branches, no local tags, no extra worktrees, no stashes.
- Every piece of work that was not in `main` lives in a remote branch (by default `backup/<branch>-<YYYYMMDD>`; you choose the name).
- Optionally, all those pieces joined into one remote branch (for example `backup/uniao-20261201`), with conflicts solved and explained.
- A short summary in plain words, like this one:

```
Final state
  Local repository has only `main`, equal to origin/main (6b0bccb).

Saved on the remote
  feat-x            -> backup/feat-x-20261201
  worktree wt-dirty -> backup/wip-20261201 (2 uncommitted files)
  feature-pushed    -> already on origin/feature-pushed (no copy needed)

Joined branch
  backup/uniao-20261201 = feat-x + feat-y, 1 conflict in app.txt solved, tests: not run

Deleted locally
  6 branches, 3 worktrees, 2 tags, 1 stash

Pending
  nothing

Safety net: deleted local commits stay in the local reflog for about 90 days.
```

## Rules the skill follows

1. Cleaning means cleaning the whole local environment (branches, tags, worktrees, stashes) and leaving only an up-to-date `main`.
2. Before deleting anything, it checks every branch, worktree, stash and tag. For each one with work that is not in `main`, it asks whether to save it to a remote backup branch and clean it, discard it, or keep it.
3. When two or more saved items carry code, it tells you ("I noticed there are changes in branch X and branch Y that are not in main") and asks whether to join them into one remote branch. If yes, it merges them, solves the conflicts (asking when the right answer is not clear), and asks before running any tests.
4. When everything is safe, it deletes all local branches and keeps on the remote only what you asked to keep. Remote branches and remote tags are never deleted.
5. End state: local git clean with only `main`; every backup and the joined branch live on the remote, not locally.
6. At the end it shows a plain, short summary of what it did.

Safety: no `git push --force`, no `git reset --hard`, no `git clean -fdx`. A local item is deleted only after its work is in `main`, or its backup is confirmed on the remote with `git ls-remote`, or you approved discarding it by name. Ignored files such as `.env` are never pushed; the skill lists them and asks before they are deleted with their worktree.

It recognizes work that reached `main` through a squash merge or a cherry-pick, so those branches are deleted without questions.

## Requirements

| Requirement | Why |
| --- | --- |
| [Claude Code](https://docs.claude.com/en/docs/claude-code) | Runs the skill |
| Git 2.38 or newer (`git --version`) | The skill uses `git merge-tree --write-tree` to detect squash merges |
| Bash (Git Bash on Windows, any shell on macOS and Linux) | Runs `scripts/inventory.sh` |
| A remote named `origin` where you can push | Backups are pushed there |
| GitHub CLI `gh` (optional) | Checks your push permission on GitHub repositories |

## Install

### Option 1: plugin (recommended)

Run in a terminal:

```bash
claude plugin marketplace add lukeware-hub/git-cleanup-main
claude plugin install git-cleanup-main@git-cleanup-main
```

Or inside a Claude Code session:

```
/plugin marketplace add lukeware-hub/git-cleanup-main
/plugin install git-cleanup-main@git-cleanup-main
```

Then restart Claude Code (or start a new session) so the skill loads.

Check it:

```bash
claude plugin list
```

The list shows `git-cleanup-main@git-cleanup-main`.

### Option 2: manual copy

macOS or Linux:

```bash
git clone https://github.com/lukeware-hub/git-cleanup-main.git
mkdir -p ~/.claude/skills
cp -R git-cleanup-main/skills/git-cleanup-main ~/.claude/skills/
```

Windows (PowerShell):

```powershell
git clone https://github.com/lukeware-hub/git-cleanup-main.git
New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
Copy-Item -Recurse .\git-cleanup-main\skills\git-cleanup-main "$env:USERPROFILE\.claude\skills\"
```

Check that this file exists: `~/.claude/skills/git-cleanup-main/SKILL.md` (on Windows `%USERPROFILE%\.claude\skills\git-cleanup-main\SKILL.md`). Restart Claude Code.

Use only one of the two options. If you had an older manual copy and now install the plugin, remove the folder `~/.claude/skills/git-cleanup-main` so the skill is not loaded twice.

## Instructions for Claude Code

If a user gives you this README and asks you to install the skill, do this:

1. Check the requirements: run `git --version` (must be 2.38 or newer) and `claude --version`. If Git is older, tell the user and stop.
2. Install the plugin:
   ```bash
   claude plugin marketplace add lukeware-hub/git-cleanup-main
   claude plugin install git-cleanup-main@git-cleanup-main
   ```
   If `claude plugin marketplace list` already shows `git-cleanup-main`, run `claude plugin marketplace update git-cleanup-main` instead of the first command.
3. Confirm: `claude plugin list` must show `git-cleanup-main@git-cleanup-main` with status enabled.
4. Look for an old manual copy at `~/.claude/skills/git-cleanup-main` (Windows: `%USERPROFILE%\.claude\skills\git-cleanup-main`). It may be an older skill with the same name and different rules (for example one that keeps unmerged branches locally instead of saving them on the remote). If it exists, show the user what is inside and ask before deleting it: with both loaded, either one may answer a request.
5. Tell the user to restart Claude Code or open a new session, then use it as shown in "Usage".

If the `claude plugin` command is not available, use "Option 2: manual copy" above.

## Usage

Inside a repository, ask in natural language:

- "limpa o repositório, deixa só a main"
- "clean up my local branches and worktrees"
- "delete merged branches and sync main"

Or type the command. Installed as a plugin, it is `/git-cleanup-main:git-cleanup-main`; installed by manual copy, it is `/git-cleanup-main`.

The skill speaks the language of your session.

## How it works

1. **Inventory (read-only):** `scripts/inventory.sh` fetches `origin`, finds the default branch and classifies every branch, worktree, stash and tag as already in `main`, already on the remote, or needing a decision. You see a short table before anything changes.
2. **One decision per item:** save to the remote and clean (recommended), discard, or keep. You choose each backup name (a name is suggested). Every push is confirmed with `git ls-remote` before the local copy is removed.
3. **Optional join:** two or more saved items can be merged into one remote branch, in a temporary worktree that is removed afterwards.
4. **Local cleanup:** removes the other worktrees, switches to `main`, updates it from `origin/main` (fast-forward, or `git reset --keep` after its local commits were saved), deletes local branches, local tags and stashes, and runs `git gc`. It also offers to stop fetching tags in that repository, so they do not come back on the next `git fetch`.
5. **Summary:** what was saved and where, what was joined, what was deleted, what was discarded with your approval, and anything still pending.

How each kind of work is saved:

| Work | Saved as |
| --- | --- |
| Local branch, or local commits on `main` | The branch pushed under the backup name |
| Branch already pushed with the same commits | Nothing new: its remote branch is the backup |
| Branch with commits its remote branch lacks | Pushed to its own remote branch, or under a new backup name |
| Detached worktree with commits | That commit pushed under the backup name |
| Worktree with uncommitted or new files | A new backup branch with one commit holding those files; your branch is not changed |
| Stash | Rebuilt as a normal commit (including its new files) and pushed under the backup name |
| Local tag | Pushed to the remote (a tag that differs from the remote one goes under a new name) |

## Run the tests

`tests/make-sandbox.sh` builds a throwaway repository with every case above (squash merge, stash with new files, dirty worktree with `.env`, conflicting branches, `main` ahead of the remote, local tags):

```bash
bash tests/make-sandbox.sh /tmp/git-cleanup-sandbox
bash skills/git-cleanup-main/scripts/inventory.sh /tmp/git-cleanup-sandbox/work
```

Then open Claude Code in `/tmp/git-cleanup-sandbox/work` and ask it to clean the repository.

## Update

```bash
claude plugin marketplace update git-cleanup-main
claude plugin update git-cleanup-main@git-cleanup-main
```

For the manual copy, pull the repository and copy the folder again.

## Uninstall

```bash
claude plugin uninstall git-cleanup-main@git-cleanup-main
claude plugin marketplace remove git-cleanup-main
```

For the manual copy, delete `~/.claude/skills/git-cleanup-main`.

## License

[MIT](LICENSE)
