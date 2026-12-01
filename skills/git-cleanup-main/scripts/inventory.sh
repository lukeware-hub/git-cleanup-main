#!/usr/bin/env bash
# Read-only inventory: says what in the local repository is not in the remote default branch.
# Usage: bash inventory.sh [repo-path]. Changes nothing except refreshing origin's refs.
set -uo pipefail

cd "${1:-.}" || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR not a git repository"; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { echo "ERROR no remote named origin"; exit 1; }
git fetch origin --prune --no-tags --quiet || { echo "ERROR cannot reach origin"; exit 1; }

default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"
[ -z "$default" ] && git remote set-head origin --auto >/dev/null 2>&1 &&
  default="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"
default="${default:-origin/main}"
main="${default#origin/}"
main_tree="$(git rev-parse "$default^{tree}")"

# A commit is in main when it is an ancestor, or when merging it into main changes nothing (squash, cherry-pick).
in_main() {
  git merge-base --is-ancestor "$1" "$default" 2>/dev/null && return 0
  [ "$(git merge-tree --write-tree "$default" "$1" 2>/dev/null | head -n1)" = "$main_tree" ]
}
ahead() { git rev-list --count "$default..$1"; }

echo "DEFAULT $main"
echo "ORIGIN $(git remote get-url origin)"
echo "CURRENT $(git branch --show-current || true)"

echo "## BRANCHES"
git for-each-ref --format='%(refname:short)|%(upstream:short)' refs/heads | while IFS='|' read -r b up; do
  if in_main "$b"; then state=IN_MAIN
  else
    remote="$up"; [ -z "$remote" ] && git rev-parse -q --verify "refs/remotes/origin/$b" >/dev/null && remote="origin/$b"
    if [ -n "$remote" ] && git merge-base --is-ancestor "$b" "$remote" 2>/dev/null; then state="ON_REMOTE $remote"
    elif [ -n "$remote" ]; then state="AHEAD_OF_REMOTE $remote +$(git rev-list --count "$remote..$b")"
    else state=ONLY_LOCAL; fi
  fi
  [ "$b" = "$main" ] && [ "$state" != IN_MAIN ] && state="MAIN_HAS_LOCAL_COMMITS +$(ahead "$b")"
  [ "$state" = IN_MAIN ] && n=0 || n="$(ahead "$b")"
  echo "$b | $state | commits-not-in-main=$n | last: $(git log -1 --format='%h %s' "$b")"
done

echo "## WORKTREES"
git worktree list --porcelain | awk '/^worktree /{p=substr($0,10)} /^HEAD /{h=$2} /^branch /{b=$2} /^detached/{b="DETACHED"} /^locked/{l="LOCKED"} /^$/{print p"|"h"|"b"|"l; p=h=b=l=""} END{if(p)print p"|"h"|"b"|"l}' |
while IFS='|' read -r path head branch locked; do
  [ -d "$path" ] || { echo "$path | MISSING (prune)"; continue; }
  dirty="$(git -C "$path" status --porcelain --untracked-files=all | wc -l | tr -d ' ')"
  info="branch=${branch#refs/heads/} | uncommitted-files=$dirty"
  if [ "$branch" = DETACHED ]; then
    if in_main "$head"; then info="$info | head IN_MAIN"; else info="$info | head NOT_IN_MAIN +$(ahead "$head") $head"; fi
  fi
  [ -n "$locked" ] && info="$info | LOCKED"
  [ -f "$path/.gitmodules" ] && info="$info | HAS_SUBMODULES"
  # Build and dependency folders can be rebuilt; any other ignored file may be unique (for example .env).
  rebuildable='(^|/)(node_modules|dist|build|out|target|coverage|\.next|\.nuxt|\.cache|\.venv|venv|__pycache__|\.pytest_cache|\.gradle|bin|obj|\.turbo|\.parcel-cache)/$'
  all_ignored="$(git -C "$path" ls-files --others --ignored --exclude-standard --directory)"
  ignored="$(printf '%s\n' "$all_ignored" | grep -Ev "$rebuildable" | grep -v '^$' | head -n 20 | tr '\n' ' ')"
  rebuilt="$(printf '%s\n' "$all_ignored" | grep -E "$rebuildable" | head -n 20 | tr '\n' ' ')"
  [ -n "$ignored" ] && info="$info | ignored-to-review: $ignored"
  [ -n "$rebuilt" ] && info="$info | rebuildable-ignored: $rebuilt"
  echo "$path | $info"
done

echo "## STASHES"
git stash list --format='%gd|%H|%s' | while IFS='|' read -r ref sha msg; do
  untracked=no; git rev-parse -q --verify "$sha^3" >/dev/null && untracked=yes
  echo "$ref | base=$(git rev-parse --short "$sha^1") | has-untracked=$untracked | $msg"
done

echo "## TAGS"
remote_tags="$(git ls-remote --tags origin 2>/dev/null | grep -v '\^{}$')"
git for-each-ref --format='%(refname:short)|%(objectname)' refs/tags | while IFS='|' read -r t sha; do
  rsha="$(printf '%s\n' "$remote_tags" | awk -v r="refs/tags/$t" '$2==r{print $1}')"
  if [ -z "$rsha" ]; then echo "$t | LOCAL_ONLY"
  elif [ "$rsha" = "$sha" ]; then echo "$t | SAME_ON_REMOTE"
  else echo "$t | DIFFERENT_ON_REMOTE"; fi
done
echo "## END"
