#!/usr/bin/env bash
# Generates aux_sys (PLL + JTAG UART) and compiles the Quartus project.
# Needs gen/ (scripts/gen-rtl.sh) and project/rocket_ram.hex (scripts/build-sw.sh).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/../scripts/env.sh"
[ -f "$HERE/gen/files.qsf" ] || { echo "ERROR: run scripts/gen-rtl.sh first" >&2; exit 1; }
[ -f "$HERE/project/rocket_ram.hex" ] || { echo "ERROR: run scripts/build-sw.sh first" >&2; exit 1; }

echo ">> Generating aux_sys (Platform Designer) ..."
cd "$HERE/soc"
qsys-script --script=build_aux.tcl
qsys-generate aux_sys.qsys --synthesis=VERILOG --output-directory=aux_sys

echo ">> Compiling the Quartus project (map/fit/sta/asm) ..."
cd "$HERE/project"
quartus_map rocket_de10
quartus_fit rocket_de10
quartus_sta rocket_de10
quartus_asm rocket_de10
echo ">> Done. .sof at: $HERE/project/output_files/rocket_de10.sof"
