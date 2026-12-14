#!/usr/bin/env bash
# Muestra qué aportó el proyecto en cada fork, comparado con la versión original.
# Uso: scripts/show-changes.sh [-p]     (-p muestra además el diff completo)
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
MODE=--stat
[ "$1" = -p ] && MODE=-p

show() {  # repo, rama del proyecto, url del original, rama del original
    local repo=$1 branch=$2 url=$3 upbranch=$4
    [ -e "$repo/.git" ] || { echo "(falta $repo: git submodule update --init --recursive)"; return; }
    git -C "$repo" fetch -q "$url" "$upbranch" 2>/dev/null || true
    local base; base=$(git -C "$repo" merge-base HEAD FETCH_HEAD 2>/dev/null || git -C "$repo" rev-parse HEAD~1)
    echo "== ${repo#$ROOT/}  (rama $branch, base original ${base:0:8})"
    git -C "$repo" log --format='   %h %an: %s' "$base..HEAD"
    git -C "$repo" diff $MODE "$base" HEAD -- . ':(exclude)generators/rocket-chip'
    echo
}

show "$ROOT/chipyard" crypto-core https://github.com/ucb-bar/chipyard.git main
show "$ROOT/chipyard/generators/rocket-chip" crypto https://github.com/chipsalliance/rocket-chip.git master
