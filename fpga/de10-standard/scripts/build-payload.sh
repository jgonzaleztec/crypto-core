#!/usr/bin/env bash
# Builds a program for the UART loader: linked at the APP region of
# sw/memory.ld (0x8000_1000), stack at the end of RAM, sw/payload/crt0.S as
# start-up (main() may return: the loader then waits for the next program).
# Load it with: host/load.py build/<name>.elf
# Usage: scripts/build-payload.sh program.c [more.c ...]   -> build/<program>.elf
# OPT sets the optimization (default -O2; fw/benchmarks use OPT=-O0, as in
# fw/Makefile, to match their reference cycle counts).
set -eo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ $# -ge 1 ] || { echo "Usage: $0 program.c [more.c ...]" >&2; exit 1; }
SRCS=(); for s in "$@"; do SRCS+=("$(realpath "$s")"); done
source "$HERE/scripts/toolchain.sh"
NAME="$(basename "${SRCS[0]}" .c)"

# ISA: from the SoC that Chipyard generated (gen/soc.dts, copied by
# gen-rtl.sh): with an FPU (F and D in riscv,isa) rv64gc/lp64d, otherwise,
# and when gen/ is missing, rv64imac/lp64 with the FPU left off. MARCH and
# MABI override it.
if [ -z "${MARCH:-}" ]; then
    ISA=""
    [ -f "$HERE/gen/soc.dts" ] && ISA="$(sed -n 's/.*riscv,isa = "\([^"]*\)".*/\1/p' "$HERE/gen/soc.dts" | head -1)"
    BASE="${ISA%%_*}"; BASE="${BASE#rv64}"
    case "$BASE" in
        *d*|*g*) MARCH=rv64gc MABI=lp64d WHY="SoC ISA $ISA" ;;
        "")      MARCH=rv64imac_zicsr_zifencei MABI=lp64 WHY="no gen/soc.dts (run scripts/gen-rtl.sh); default, no FPU" ;;
        *)       MARCH=rv64imac_zicsr_zifencei MABI=lp64 WHY="SoC ISA $ISA, no FPU" ;;
    esac
else
    MABI="${MABI:-lp64d}" WHY="MARCH/MABI set"
fi
echo ">> -march=$MARCH -mabi=$MABI ($WHY)"
if ! riscv64-unknown-elf-gcc "${CFLAGS[@]}" "${OPT:--O2}" -march="$MARCH" -mabi="$MABI" \
        -T "$HERE/sw/payload/payload.ld" -o "$OUT/$NAME.elf" \
        "$HERE/sw/payload/crt0.S" "${SRCS[@]}" "$HERE/sw/payload/mem.c" -lgcc; then
    if [ "$MABI" = lp64 ]; then
        echo "NOTE: Chipyard's toolchain has libgcc only for lp64d, so a program built" >&2
        echo "      without an FPU cannot use float/double (no soft-float library)." >&2
    fi
    exit 1
fi
riscv64-unknown-elf-size "$OUT/$NAME.elf"
echo ">> build/$NAME.elf. Load it with: host/load.py build/$NAME.elf"
