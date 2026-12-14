#!/usr/bin/env bash
# Compila un programa bare-metal y lo corre en el simulador (carga estática en 0x80000000).
# Uso: scripts/run-fw.sh rocket-crypto-core/tests/crypto/aes_accelerator_test.c
# Deja el ELF y la salida UART en build/fw/<nombre>.{elf,log}.
# Cada corrida incluye la espera de 20M ciclos de startup.S para vaciar la UART:
# en Verilator tarda unos minutos.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
MAX_CYCLES=${MAX_CYCLES:-200000000}
SRC=$(realpath "${1:?uso: $0 <programa.c>}")
NAME=$(basename "$SRC" .c)
FW=$ROOT/rocket-crypto-core/tests/crypto
OUT=$ROOT/build/fw
SIM=$ROOT/chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG

source "$(conda info --base)/etc/profile.d/conda.sh"
source "$ROOT/chipyard/env.sh" >/dev/null
[ -x "$SIM" ] || { echo "ERROR: no existe $SIM (corra scripts/build-sim.sh)" >&2; exit 1; }
mkdir -p "$OUT"

# -mcmodel=medany es obligatorio: el código vive en 0x80000000, fuera del alcance de medlow.
riscv64-unknown-elf-gcc -O0 -static -nostartfiles -mcmodel=medany \
    -march=rv64gc -mabi=lp64d -Wl,--no-warn-rwx-segments \
    -T "$FW/bootloader.ld" -o "$OUT/$NAME.elf" "$FW/startup.S" "$SRC"

cd "$OUT"
set +e
"$SIM" +permissive +max-cycles="$MAX_CYCLES" +permissive-off "$OUT/$NAME.elf" 2>&1 | tee "$NAME.log"
rc=${PIPESTATUS[0]}
echo "== $NAME: código de salida $rc (0 = tohost PASS)"
exit $rc
