#!/usr/bin/env bash
# Shows what this project changes in each fork compared to upstream.
# Usage: scripts/show-changes.sh [-p]     (-p also prints the full diff)
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
MODE=--stat
[ "$1" = -p ] && MODE=-p

show() {  # repo, project branch, upstream url, upstream branch
    local repo=$1 branch=$2 url=$3 upbranch=$4
    [ -e "$repo/.git" ] || { echo "($repo missing: git submodule update --init --recursive)"; return; }
    git -C "$repo" fetch -q "$url" "$upbranch" 2>/dev/null || true
    local base; base=$(git -C "$repo" merge-base HEAD FETCH_HEAD 2>/dev/null || git -C "$repo" rev-parse HEAD~1)
    echo "== ${repo#$ROOT/}  (branch $branch, upstream base ${base:0:8})"
    git -C "$repo" log --format='   %h %an: %s' "$base..HEAD"
    git -C "$repo" diff $MODE "$base" HEAD -- . ':(exclude)generators/rocket-chip'
    echo
}

show "$ROOT/chipyard" crypto-core https://github.com/ucb-bar/chipyard.git main
show "$ROOT/chipyard/generators/rocket-chip" crypto https://github.com/chipsalliance/rocket-chip.git master
