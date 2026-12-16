#!/usr/bin/env bash
# Programs the DE10-Standard FPGA over its on-board USB-Blaster II (volatile).
# The JTAG chain is HPS (device 1) + FPGA (device 2).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$HERE/../scripts/env.sh"
# Board selection: JTAG_CABLE / JTAG_DEVICE (see ../scripts/env.sh).
fpga_program "$HERE/project/output_files/aes_de10.sof" "$HERE/project/ram.hex"
