#!/usr/bin/env bash
# Runs the CI simulation tests (fw/ci/*.sh) one by one and prints a PASS/FAIL summary.
# Usage: scripts/run-sim-tests.sh [test ...]     (e.g. aes_isa uart_boot; default: all)
# Needs the simulator (scripts/build-sim.sh, or SIM=...) and `make -C fw ci`;
# see fw/ci/lib.sh for SIM, FW_CI and MAX_CYCLES. Logs in build/sim-tests/<test>.log.
# Each test takes about a minute in Verilator. Writes a Markdown summary to
# $GITHUB_STEP_SUMMARY when it runs in GitHub Actions.
set -o pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LOGS=$ROOT/build/sim-tests
TIMEOUT=${TIMEOUT:-1800}
mkdir -p "$LOGS"

if [ $# -gt 0 ]; then
    TESTS=("$@")
else
    TESTS=()
    for f in "$ROOT"/fw/ci/*.sh; do
        [ "$(basename "$f")" = lib.sh ] || TESTS+=("$(basename "$f" .sh)")
    done
fi

declare -A RESULT SECS
n=0
for t in "${TESTS[@]}"; do
    n=$((n + 1))
    echo
    echo "==> [$n/${#TESTS[@]}] $t: $(sed -n 2p "$ROOT/fw/ci/$t.sh" | sed 's/^# //')"
    start=$SECONDS
    timeout "$TIMEOUT" "$ROOT/fw/ci/$t.sh" 2>&1 | tee "$LOGS/$t.log"
    rc=$?
    SECS[$t]=$((SECONDS - start))
    case $rc in 0) RESULT[$t]=PASS ;; 124) RESULT[$t]=TIMEOUT ;; *) RESULT[$t]="FAIL($rc)" ;; esac
    echo "<== $t: ${RESULT[$t]} in ${SECS[$t]} s"
done

failed=0
echo
echo "Summary"
printf '  %-12s %-10s %s\n' TEST RESULT TIME
for t in "${TESTS[@]}"; do
    printf '  %-12s %-10s %4s s\n' "$t" "${RESULT[$t]}" "${SECS[$t]}"
    [ "${RESULT[$t]}" = PASS ] || failed=$((failed + 1))
done
echo "$(( ${#TESTS[@]} - failed )) passed, $failed failed"

if [ -n "$GITHUB_STEP_SUMMARY" ]; then
    {
        echo "### SoC simulation tests"
        echo
        echo "| Test | Result | Time |"
        echo "|---|---|---|"
        for t in "${TESTS[@]}"; do
            icon=":white_check_mark:"; [ "${RESULT[$t]}" = PASS ] || icon=":x:"
            echo "| \`$t\` | $icon ${RESULT[$t]} | ${SECS[$t]} s |"
        done
    } >> "$GITHUB_STEP_SUMMARY"
fi

[ $failed = 0 ]
