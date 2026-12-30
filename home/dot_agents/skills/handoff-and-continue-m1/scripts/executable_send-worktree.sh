#!/usr/bin/env bash
# Reproduce a repository's branch, unpushed commits and uncommitted files at the
# same path on a Rex host. Leaves the local branch, index and files untouched,
# and uses no Git remote.
#
# send-worktree.sh HOST SESSION REPO SLUG [PATH...]
set -euo pipefail

die() { echo "send-worktree: $*" >&2; exit 1; }
[ $# -ge 4 ] || die "usage: send-worktree.sh HOST SESSION REPO SLUG [PATH...]"
host=$1 session=$2 slug=$4
repo=$(git -C "$3" rev-parse --show-toplevel)
shift 4
[[ $slug =~ ^[a-z0-9-]+$ ]] || die "SLUG must be lowercase words joined by hyphens"
cd "$repo"
branch=$(git symbolic-ref --quiet --short HEAD) || die "detached HEAD in $repo"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Run a command on the host, print its output, return its exit status.
remote() {
  local created block status=0
  created=$(rex -S "$host" run -s "$session" --label send-worktree --keep-open \
    --focus=false --json --wait -- "$@") || status=$?
  block=$(jq -er '.block_ids[0]' <<<"$created") || die "could not run on $host"
  rex -S "$host" capture -s "$session" -b "$block" --trim --unwrap
  rex -S "$host" block close -s "$session" "$block" >/dev/null || true
  return "$status"
}

cat >"$tmp/receive.sh" <<'REMOTE'
set -euo pipefail
die() { echo "refused: $*"; exit 1; }
mode=$1 repo=$2 branch=$3
cd "$repo" 2>/dev/null || die "$repo does not exist"
[ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$(pwd -P)" ] || die "$repo is not a repository root"
[ -z "$(git status --porcelain)" ] || die "$repo has uncommitted changes"
if [ "$mode" = inspect ]; then
  git log -n 100 --format='have %H' HEAD
  git for-each-ref --format='have %(objectname)' "refs/heads/$branch" refs/remotes/origin/HEAD
  exit
fi
ref=$4 bundle=$5
git fetch --quiet "$bundle" "+$ref:$ref"
head=$(git rev-parse "$ref^")
if git show-ref --verify --quiet "refs/heads/$branch"; then
  git merge-base --is-ancestor "refs/heads/$branch" "$head" ||
    die "branch $branch has commits the sender lacks"
  git switch --quiet "$branch"
  git merge --quiet --ff-only "$head"
else
  git switch --quiet --no-track -c "$branch" "$head"
fi
git restore --source="$ref" --worktree -- ':/'
git update-ref -d "$ref"
rm -f "$bundle"
echo "received $branch at $(git rev-parse --short HEAD)"
git status --short
REMOTE

inbox=.cache/handoff/$slug
remote mkdir -p "$inbox"
rex cp -s "$session" "$tmp/receive.sh" "$host:$inbox/"
state=$(remote bash "$inbox/receive.sh" inspect "$repo" "$branch") || die "$host $state"

exclude=()
while read -r word sha; do
  if [ "$word" = have ] && GIT_NO_LAZY_FETCH=1 git cat-file -e "$sha^{commit}" 2>/dev/null; then
    exclude+=("^$sha")
  fi
done <<<"$state"
[ ${#exclude[@]} -gt 0 ] || die "$host shares no known commit with $repo; update one of them first"

# Snapshot through a temporary index, seeded from the real one for its stat cache.
export GIT_INDEX_FILE=$tmp/index
cp "$(env -u GIT_INDEX_FILE git rev-parse --path-format=absolute --git-path index)" "$GIT_INDEX_FILE"
git read-tree --reset HEAD
if [ $# -gt 0 ]; then git add -A -- "$@"; else git add -A; fi
snapshot=$(git commit-tree "$(git write-tree)" -p HEAD -m "handoff $slug")
unset GIT_INDEX_FILE

ref=refs/handoff/$slug
git update-ref "$ref" "$snapshot"
trap 'git update-ref -d "$ref"; rm -rf "$tmp"' EXIT
git bundle create --quiet "$tmp/work.bundle" "$ref" "${exclude[@]}"

rex cp -s "$session" "$tmp/work.bundle" "$host:$inbox/"
# The receiver changes directory, so it needs the bundle's absolute path.
remote bash -c 'exec bash "$1/receive.sh" apply "$2" "$3" "$4" "$HOME/$1/work.bundle"' \
  _ "$inbox" "$repo" "$branch" "$ref" || die "$host did not take the work; see above"
