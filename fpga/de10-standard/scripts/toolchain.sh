# Sourced by build-sw.sh and build-payload.sh: RISC-V toolchain (from
# Chipyard's conda environment) and the common compiler flags.
# Expects HERE (fpga/de10-standard) to be set.
ROOT="$(cd "$HERE/../.." && pwd)"
export PYTHONNOUSERSITE=1          # ~/.local packages break Chipyard's conda env
source "$ROOT/scripts/lib.sh"
load_conda
source "$ROOT/chipyard/env.sh" >/dev/null

OUT="$HERE/build"; mkdir -p "$OUT"
# Same base flags as fw/Makefile. -L sw lets the linker scripts INCLUDE memory.ld.
CFLAGS=(-static -nostdlib -mcmodel=medany -Wl,--no-warn-rwx-segments -L "$HERE/sw")

# Value of symbol $2 in ELF $1, as a number.
elf_sym() {
    local v
    v="$(riscv64-unknown-elf-nm "$1" | awk -v s="$2" '$3 == s {print $1}')"
    [ -n "$v" ] || { echo "ERROR: no symbol $2 in $1" >&2; return 1; }
    echo $((16#$v))
}
