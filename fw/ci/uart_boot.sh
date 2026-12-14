#!/usr/bin/env bash
# UART boot: the bootloader (fw/bootloader/bootloader.c) receives uart_payload.bin
# over UART0 and jumps to it; the payload ends the run with PASS. This is the only
# test that loads firmware through the UART; the others are loaded directly.
source "$(dirname "$0")/lib.sh"
for f in bootloader.elf uart_payload.bin; do
    [ -f "$FW_CI/$f" ] || { echo "ERROR: $FW_CI/$f not found (make -C fw ci)" >&2; exit 2; }
done
python3 "$ROOT/fw/ci/uart_boot.py" "$SIM" "$FW_CI/bootloader.elf" "$FW_CI/uart_payload.bin" "$MAX_CYCLES"
