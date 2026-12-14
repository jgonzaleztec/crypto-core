#!/usr/bin/env bash
# Compiles a bare-metal program and runs it on the simulator (static load at 0x80000000).
# Usage: [FAST=1] [CFLAGS=...] scripts/run-fw.sh fw/tests/aes_accelerator_test.c
# Leaves the ELF and UART output in build/fw/<name>.{elf,log}.
# startup.S spins 20M iterations after main() to drain the UART, which takes tens of
# minutes in Verilator. FAST=1 cuts that to 200k (a few minutes per test). The spin
# happens after the rdcycle measurements, so measured cycles are unaffected.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
MAX_CYCLES=${MAX_CYCLES:-200000000}
FAST=${FAST:-0}
SRC=$(realpath "${1:?usage: $0 <program.c>}")
NAME=$(basename "$SRC" .c)
FW=$ROOT/fw/common
OUT=$ROOT/build/fw
SIM=$ROOT/chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG

source "$ROOT/scripts/lib.sh"
load_conda
source "$ROOT/chipyard/env.sh" >/dev/null
[ -x "$SIM" ] || { echo "ERROR: $SIM not found (run scripts/build-sim.sh)" >&2; exit 1; }
mkdir -p "$OUT"

# -mcmodel=medany is required: code lives at 0x80000000, out of reach of medlow.
EXTRA=($CFLAGS)
[ "$FAST" = 1 ] && EXTRA+=(-DUART_DRAIN_ITERS=200000)
riscv64-unknown-elf-gcc -O0 -static -nostdlib -mcmodel=medany \
    -march=rv64gc -mabi=lp64d -Wl,--no-warn-rwx-segments "${EXTRA[@]}" \
    -T "$FW/bootloader.ld" -o "$OUT/$NAME.elf" "$FW/startup.S" "$SRC" -lgcc

cd "$OUT"
set +e
"$SIM" +permissive +max-cycles="$MAX_CYCLES" +permissive-off "$OUT/$NAME.elf" 2>&1 | tee "$NAME.log"
rc=${PIPESTATUS[0]}
echo "== $NAME: exit code $rc (0 = tohost PASS)"
exit $rc
