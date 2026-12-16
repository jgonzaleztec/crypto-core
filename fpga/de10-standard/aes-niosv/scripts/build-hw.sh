#!/usr/bin/env bash
# Generates soc_sys (Platform Designer) and compiles the Quartus project to a .sof.
# Usage: scripts/build-hw.sh [--soc-only]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/../scripts/env.sh"

echo ">> Generating soc_sys (Platform Designer) ..."
cd "$HERE/soc"
qsys-script --script=build_soc.tcl
qsys-generate soc_sys.qsys --synthesis=VERILOG --output-directory=soc_sys

[ "${1:-}" = "--soc-only" ] && { echo ">> soc_sys ready."; exit 0; }

# ram.hex must exist before synthesis; build-sw.sh replaces it later.
[ -f "$HERE/project/ram.hex" ] || : > "$HERE/project/ram.hex"

echo ">> Compiling the Quartus project (map/fit/sta/asm) ..."
cd "$HERE/project"
quartus_map aes_de10
quartus_fit aes_de10
quartus_sta aes_de10
quartus_asm aes_de10
echo ">> Done. .sof at: $HERE/project/output_files/aes_de10.sof"
