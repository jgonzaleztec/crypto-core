# Shared by the CI simulation tests in fw/ci/*.sh (meant to be sourced).
#
# Environment:
#   SIM         simulator binary (default: the local build in chipyard/sims/verilator,
#               or a packaged one from scripts/pack-sim.sh)
#   FW_CI       directory with the test ELFs (default: build/fw/ci, from `make -C fw ci`)
#   MAX_CYCLES  simulation limit per test (default: 5M; the tests need far fewer)

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
FW_CI=${FW_CI:-$ROOT/build/fw/ci}
MAX_CYCLES=${MAX_CYCLES:-5000000}
SIM=${SIM:-$ROOT/chipyard/sims/verilator/simulator-chipyard.harness-${CONFIG:-CryptoSoCConfig}}

[ -x "$SIM" ] || { echo "ERROR: simulator $SIM not found (scripts/build-sim.sh)" >&2; exit 2; }

# Explains a "*** FAILED *** (exit code = N)" from the simulator: the firmware returns
# the number of the CHECK that failed, so show that line of its source.
explain_failure() {  # test name, simulator output
    local code
    code=$(grep -oE 'exit code = *[0-9]+' <<<"$2" | grep -oE '[0-9]+' | tail -1)
    [ -n "$code" ] || return 0
    echo "Failed at CHECK($code) in fw/ci/$1.c:"
    # Either a literal CHECK(N, ...) or a computed one whose comment lists N.
    grep -nE "CHECK\($code,|CHECK\(.*//.*\b$code\b" "$ROOT/fw/ci/$1.c" | sed 's/^/  /'
}

# Runs build/fw/ci/<name>.elf; passes if the firmware writes tohost = 1.
run_elf() {  # name
    local elf=$FW_CI/$1.elf out rc
    [ -f "$elf" ] || { echo "ERROR: $elf not found (make -C fw ci)" >&2; return 2; }
    out=$("$SIM" +permissive +max-cycles="$MAX_CYCLES" +permissive-off "$elf" 2>&1)
    rc=$?
    echo "$out"
    [ $rc = 0 ] || explain_failure "$1" "$out"
    return $rc
}
