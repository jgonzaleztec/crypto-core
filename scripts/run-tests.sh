#!/usr/bin/env bash
# Runs the firmware suite on the simulator and summarizes PASS/FAIL and cycles.
# Usage: scripts/run-tests.sh [prog.c ...]   (env: JOBS=4, FAST=1, TIMEOUT=1800)
# Without arguments it runs fw/tests/aes_*.c and fw/benchmarks/*.c (11 programs).
# Needs scripts/build-sim.sh. Output in build/fw/<test>.{elf,log}; summary in build/fw/summary.txt.
#
# With FAST=1 (default) startup.S spins 200k iterations instead of 20M; each test takes
# about 3-10 min in Verilator. aes_acelerador_test also has its own 5M-iteration delay()
# and usually hits TIMEOUT; its result is still readable in the UART log.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
JOBS=${JOBS:-4}
export FAST=${FAST:-1} TIMEOUT=${TIMEOUT:-1800} ROOT
OUT=$ROOT/build/fw
cd "$ROOT"
TESTS=(fw/tests/aes_accelerator_test.c fw/tests/aes_isa_test.c fw/benchmarks/*.c)
[ $# -gt 0 ] && TESTS=("$@")
mkdir -p "$OUT"
cd "$ROOT"

run_one() {
    local n; n=$(basename "$1" .c)
    timeout "$TIMEOUT" "$ROOT/scripts/run-fw.sh" "$1" > "$ROOT/build/fw/$n.run" 2>&1
    echo "$? $n"
}
export -f run_one
printf '%s\n' "${TESTS[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one {}' > "$OUT/rc.txt"

{
    printf '%-22s %-8s %-6s %s\n' TEST TOHOST UART CYCLES
    for src in "${TESTS[@]}"; do
        n=$(basename "$src" .c)
        rc=$(awk -v n="$n" '$2==n{print $1}' "$OUT/rc.txt")
        log=$OUT/$n.log
        case "$rc" in 0) th=PASS ;; 124) th=TIMEOUT ;; *) th="FAIL($rc)" ;; esac
        txt=""; [ -f "$log" ] && txt=$(tr -d '\r' < "$log")
        if grep -qx FAIL <<<"$txt"; then uart=FAIL; elif grep -qx PASS <<<"$txt"; then uart=PASS; else uart=-; fi
        cy=$(grep -iE '^(cy|cym):' <<<"$txt" | tr '\n' ' ' || true)
        printf '%-22s %-8s %-6s %s\n' "$n" "$th" "$uart" "$cy"
    done
} | tee "$OUT/summary.txt"

! grep -qE ' (FAIL|FAIL\([0-9]+\)) ' "$OUT/summary.txt"
