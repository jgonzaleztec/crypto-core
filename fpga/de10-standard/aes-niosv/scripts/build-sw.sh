#!/usr/bin/env bash
# Builds the Nios V firmware (HAL BSP + app) into ram.hex and updates the .sof
# without a re-fit. Usage: scripts/build-sw.sh [src_dir]   (default: sw/aes_test)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/../scripts/env.sh"
SRC="$(cd "${1:-$HERE/sw/aes_test}" && pwd)"
SOPC="$HERE/soc/soc_sys.sopcinfo"
[ -f "$SOPC" ] || { echo "ERROR: missing $SOPC. Run scripts/build-hw.sh --soc-only" >&2; exit 1; }

rm -rf "$HERE/build"; mkdir -p "$HERE/build"
echo ">> BSP (HAL) ..."
niosv-bsp --create --type=hal --sopcinfo="$SOPC" "$HERE/build/bsp/settings.bsp"
echo ">> App ..."
niosv-app --app-dir="$HERE/build/app" --bsp-dir="$HERE/build/bsp" \
          --srcs="$SRC" --elf-name=firmware.elf
cmake -G "Unix Makefiles" -S "$HERE/build/app" -B "$HERE/build/app/build" >/dev/null
make -C "$HERE/build/app/build"

cp "$HERE/build/app/build/ram.hex" "$HERE/project/ram.hex"
echo ">> ram.hex copied to project/. Updating the .sof (no re-fit) ..."
cd "$HERE/project"
if [ -d db ]; then
    quartus_cdb aes_de10 --update_mif
    quartus_asm aes_de10
    echo ">> Done. .sof updated with the firmware."
else
    echo ">> No compiled project yet: run scripts/build-hw.sh to build the .sof."
fi
