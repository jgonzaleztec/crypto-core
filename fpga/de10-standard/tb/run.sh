#!/usr/bin/env bash
# Runs the board-RTL testbenches with Icarus Verilog (iverilog -g2012).
# Usage: tb/run.sh   (from anywhere; prints PASS/FAIL per testbench)
set -eo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RTL="$HERE/../rtl"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
cp "$HERE"/*.hex "$WORK/"
fail=0
run() {
    local tb="$1"; shift
    iverilog -g2012 -o "$WORK/$tb" "$HERE/$tb.sv" "$@" 2>/dev/null
    if (cd "$WORK" && vvp -n "$tb") | grep -q '^PASS'; then
        echo "PASS  $tb"
    else
        echo "FAIL  $tb"; fail=1
    fi
}
run tb_axi4_ram          "$RTL/axi4_ram.sv"
run tb_uart_jtag_bridge  "$RTL/uart_jtag_bridge.sv"
run tb_scratchpad_mem    "$RTL/scratchpad_mem.sv"
exit $fail
