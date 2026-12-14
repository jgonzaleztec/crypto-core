#!/usr/bin/env bash
# Compares the summary produced by run-tests.sh with the expected results.
# Usage: scripts/check-results.sh [expected=fw/expected.txt] [summary=build/fw/resumen.txt]
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
EXP=${1:-$ROOT/fw/expected.txt}
SUM=${2:-$ROOT/build/fw/resumen.txt}
[ -f "$SUM" ] || { echo "ERROR: missing $SUM (run scripts/run-tests.sh first)" >&2; exit 2; }

fail=0
while read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    want=$(echo "$line" | tr -s ' ')
    name=${want%% *}
    got=$(awk -v n="$name" '$1==n' "$SUM" | tr -s ' ' | sed 's/ $//')
    if [ "$got" = "$want" ]; then
        echo "OK    $want"
    else
        echo "FAIL  expected: $want"
        echo "      got:      ${got:-<missing>}"
        fail=1
    fi
done < "$EXP"
exit $fail
