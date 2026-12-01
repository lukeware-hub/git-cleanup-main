#!/usr/bin/env bash
# Builds a throwaway repository with every case the skill must handle.
# Usage: bash tests/make-sandbox.sh <empty-folder>
set -euo pipefail

root="${1:?give an empty folder}"
mkdir -p "$root"
cd "$root"
root="$(pwd)"

g() { git -c core.autocrlf=false -c user.name=Sandbox -c user.email=sandbox@example.com "$@"; }
commit() { echo "$2" >> "$1"; g add -A; g commit -qm "$3"; }

git init -q --bare -b main origin.git

# A second clone plays "the team": it pushes main, merges and a third-party branch.
g clone -q origin.git team 2>/dev/null
cd team
printf 'line one\n' > app.txt
printf '.env\nnode_modules/\n' > .gitignore
g add -A && g commit -qm "initial"
g tag v0.1
g push -q origin main v0.1

g switch -qc other-dev
commit other.txt "work of someone else" "third-party work"
g push -q origin other-dev

g switch -q main
g switch -qc merged
commit merged.txt "merged work" "merged work"
g switch -q main
g merge -q --no-ff merged -m "merge merged"
g push -q origin main merged
cd "$root"

# The user's clone.
g clone -q origin.git work 2>/dev/null
cd work

# Squash-merged branch: three local commits, main gets one squashed commit.
g switch -qc squashed
commit squash.txt "s1" "squash part 1"
commit squash.txt "s2" "squash part 2"
commit squash.txt "s3" "squash part 3"
cd "$root/team"
g pull -q
printf 's1\ns2\ns3\n' > squash.txt
g add -A && g commit -qm "squashed feature (#1)"
g push -q origin main
cd "$root/work"
g switch -q main
g pull -q

# Branch already identical on the remote.
g switch -qc feature-pushed
commit pushed.txt "pushed work" "pushed work"
g push -q -u origin feature-pushed

# Branch ahead of its remote by one commit.
g switch -qc feature-ahead main
commit ahead.txt "ahead 1" "ahead 1"
g push -q -u origin feature-ahead
commit ahead.txt "ahead 2" "ahead 2 not pushed"

# Two local branches that conflict with each other.
g switch -qc feat-x main
printf 'line one from X\n' > app.txt && g commit -qam "X changes line one"
g switch -qc feat-y main
printf 'line one from Y\n' > app.txt && g commit -qam "Y changes line one"

# Local main with a commit that was never pushed.
g switch -q main
commit notes.txt "local note on main" "unpushed commit on main"

# Stash holding a tracked change and an untracked file.
echo "stashed change" >> app.txt
echo "untracked in stash" > stash-new.txt
g stash push -q -u -m "stash with new file"

# Worktree with uncommitted work, a new file and ignored files.
g branch wip origin/main
g worktree add -q ../wt-dirty wip
cd ../wt-dirty
echo "dirty edit" >> app.txt
echo "brand new file" > new-file.txt
echo "SECRET=local" > .env
mkdir -p node_modules/pkg && echo "x" > node_modules/pkg/index.js
cd "$root/work"

# Detached worktrees: one clean at main, one with a new commit.
g worktree add -q --detach ../wt-detached-clean origin/main
g worktree add -q --detach ../wt-detached-commit origin/main
cd ../wt-detached-commit
commit detached.txt "detached work" "commit on detached head"
cd "$root/work"

# Local copy of a branch already merged on the remote.
g branch -q merged origin/merged

# Tags: one only local, one equal to the remote (fetched by clone).
g tag local-only feat-x

echo "sandbox ready: $root/work"
