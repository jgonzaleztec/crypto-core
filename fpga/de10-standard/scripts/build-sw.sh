#!/usr/bin/env bash
# Builds the Rocket firmware and writes the initial contents of the main
# memory (from 0x8000_0000): project/rocket_ram.mif for Quartus and
# project/rocket_ram.hex (one 64-bit word per line) for simulation.
# Usage: scripts/build-sw.sh [program.c]   (default: sw/aes_rocket_test.c)
set -eo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SRC="$(realpath "${1:-$HERE/sw/aes_rocket_test.c}")"
OUT="$HERE/build"; mkdir -p "$OUT"
NAME="$(basename "$SRC" .c)"
RAM_BASE=0x80000000
RAM_BYTES=$((64 * 1024))      # axi4_ram: ADDR_BITS = 16 in rtl/top_rocket.sv

export PYTHONNOUSERSITE=1
source "$ROOT/scripts/lib.sh"
load_conda
source "$ROOT/chipyard/env.sh" >/dev/null

# Same flags as fw/Makefile, at -O2. The UART drain after main() is short:
# on hardware the core runs at 35 MHz, not at simulation speed.
riscv64-unknown-elf-gcc -O2 -static -nostdlib -mcmodel=medany -march=rv64gc -mabi=lp64d \
    -Wl,--no-warn-rwx-segments -DUART_DRAIN_ITERS=2000000 \
    -T "$ROOT/fw/common/bootloader.ld" -o "$OUT/$NAME.elf" \
    "$ROOT/fw/common/startup.S" "$SRC" -lgcc
riscv64-unknown-elf-objcopy -O binary "$OUT/$NAME.elf" "$OUT/$NAME.bin"
riscv64-unknown-elf-size "$OUT/$NAME.elf"

# bootloader.ld puts the stack 32 KB above the image. The RAM ignores address
# bits above its size, so a stack past the end would wrap onto the program.
STACK_TOP=$((16#$(riscv64-unknown-elf-nm "$OUT/$NAME.elf" | awk '$3 == "_stack_top" {print $1}')))
RAM_END=$((RAM_BASE + RAM_BYTES))
if [ "$STACK_TOP" -gt "$RAM_END" ]; then
    printf 'ERROR: _stack_top = 0x%x is past the end of the %d KB RAM (0x%x)\n' \
        "$STACK_TOP" $((RAM_BYTES / 1024)) "$RAM_END" >&2
    exit 1
fi

python3 -I - "$OUT/$NAME.bin" "$HERE/project/rocket_ram" "$RAM_BYTES" <<'PY'
import sys
data = open(sys.argv[1], 'rb').read()
WORDS = int(sys.argv[3]) // 8
if len(data) > WORDS * 8:
    sys.exit(f"ERROR: image is {len(data)} bytes, RAM is {WORDS * 8}")
data += bytes(WORDS * 8 - len(data))
words = [int.from_bytes(data[8 * i:8 * i + 8], 'little') for i in range(WORDS)]
with open(sys.argv[2] + '.hex', 'w') as f:
    for w in words:
        f.write(f"{w:016x}\n")
with open(sys.argv[2] + '.mif', 'w') as f:
    f.write(f"WIDTH=64;\nDEPTH={WORDS};\nADDRESS_RADIX=HEX;\nDATA_RADIX=HEX;\nCONTENT BEGIN\n")
    for i, w in enumerate(words):
        f.write(f"{i:x} : {w:016x};\n")
    f.write("END;\n")
PY
echo ">> project/rocket_ram.{mif,hex} written from $NAME.elf"

if [ -d "$HERE/project/db" ]; then
    source "$HERE/scripts/env.sh" >/dev/null
    cd "$HERE/project"
    quartus_cdb rocket_de10 --update_mif
    quartus_asm rocket_de10
    echo ">> .sof updated with the firmware (no re-fit)."
fi
