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
# MARCH/MABI: the core is RV64GC today; programs for a core without FPU
# (docs/HSM_POC.md 5.2) use MARCH=rv64imac MABI=lp64.
riscv64-unknown-elf-gcc "${CFLAGS[@]}" "${OPT:--O2}" -march="${MARCH:-rv64gc}" -mabi="${MABI:-lp64d}" \
    -T "$HERE/sw/payload/payload.ld" -o "$OUT/$NAME.elf" \
    "$HERE/sw/payload/crt0.S" "${SRCS[@]}" "$HERE/sw/payload/mem.c" -lgcc
riscv64-unknown-elf-size "$OUT/$NAME.elf"
echo ">> build/$NAME.elf. Load it with: host/load.py build/$NAME.elf"
