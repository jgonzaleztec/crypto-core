#!/usr/bin/env bash
# Programs the DE10-Standard FPGA over its on-board USB-Blaster II (volatile).
# The JTAG chain is HPS (device 1) + FPGA (device 2).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/../scripts/env.sh"
SOF="$HERE/project/output_files/aes_de10.sof"
[ -f "$SOF" ] || { echo "ERROR: missing $SOF. Run scripts/build-hw.sh" >&2; exit 1; }
jtagconfig || true
quartus_pgm -c 1 -m JTAG -o "p;$SOF@2"
echo ">> FPGA configured. Read the output with: juart-terminal -c 1 -d 2 -i 0"
