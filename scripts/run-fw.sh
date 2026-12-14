#!/usr/bin/env bash
# Compila un programa bare-metal y lo corre en el simulador (carga estática en 0x80000000).
# Uso: [FAST=1] scripts/run-fw.sh rocket-crypto-core/tests/crypto/aes_accelerator_test.c
# Deja el ELF y la salida UART en build/fw/<nombre>.{elf,log}.
# startup.S espera 20M iteraciones tras main() para vaciar la UART; en Verilator eso
# son decenas de minutos. FAST=1 la reduce a 200k (unos minutos por test). La espera
# ocurre después de las mediciones con rdcycle, así que no altera los ciclos medidos.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
MAX_CYCLES=${MAX_CYCLES:-200000000}
FAST=${FAST:-0}
SRC=$(realpath "${1:?uso: $0 <programa.c>}")
NAME=$(basename "$SRC" .c)
FW=$ROOT/rocket-crypto-core/tests/crypto
OUT=$ROOT/build/fw
SIM=$ROOT/chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG

source "$ROOT/scripts/lib.sh"
load_conda
source "$ROOT/chipyard/env.sh" >/dev/null
[ -x "$SIM" ] || { echo "ERROR: no existe $SIM (corra scripts/build-sim.sh)" >&2; exit 1; }
mkdir -p "$OUT"

# -mcmodel=medany es obligatorio: el código vive en 0x80000000, fuera del alcance de medlow.
EXTRA=()
[ "$FAST" = 1 ] && EXTRA+=(-DUART_DRAIN_ITERS=200000)
riscv64-unknown-elf-gcc -O0 -static -nostartfiles -mcmodel=medany \
    -march=rv64gc -mabi=lp64d -Wl,--no-warn-rwx-segments "${EXTRA[@]}" \
    -T "$FW/bootloader.ld" -o "$OUT/$NAME.elf" "$FW/startup.S" "$SRC"

cd "$OUT"
set +e
"$SIM" +permissive +max-cycles="$MAX_CYCLES" +permissive-off "$OUT/$NAME.elf" 2>&1 | tee "$NAME.log"
rc=${PIPESTATUS[0]}
echo "== $NAME: código de salida $rc (0 = tohost PASS)"
exit $rc
