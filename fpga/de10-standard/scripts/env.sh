#!/usr/bin/env bash
# Quartus / Nios V tool environment. Usage: source scripts/env.sh
# The install is found from ALTERA_ROOT (the directory that holds quartus/,
# niosv/ and riscfree/), else from QSYS_ROOTDIR (set by the Quartus installer
# in the shell profile, <root>/quartus/sopc_builder/bin), else from quartus_sh
# on the PATH.
if [ -z "${ALTERA_ROOT:-}" ] && [ -d "${QSYS_ROOTDIR:-}" ]; then
    ALTERA_ROOT="$(cd "$QSYS_ROOTDIR/../../.." && pwd)"
fi
if [ -z "${ALTERA_ROOT:-}" ] && command -v quartus_sh >/dev/null 2>&1; then
    ALTERA_ROOT="$(cd "$(dirname "$(command -v quartus_sh)")/../.." && pwd)"
fi
if [ -z "${ALTERA_ROOT:-}" ] || [ ! -d "$ALTERA_ROOT/quartus" ]; then
    echo "ERROR: Quartus not found. Set ALTERA_ROOT to the install directory" >&2
    echo "       (the one with quartus/, niosv/, riscfree/), or set QSYS_ROOTDIR," >&2
    echo "       or put quartus_sh on PATH." >&2
    return 1 2>/dev/null || exit 1
fi
export ALTERA_ROOT
export QUARTUS_ROOTDIR="$ALTERA_ROOT/quartus"
export PATH="$QUARTUS_ROOTDIR/bin:$QUARTUS_ROOTDIR/sopc_builder/bin:$ALTERA_ROOT/niosv/bin:$ALTERA_ROOT/riscfree/toolchain/riscv32-unknown-elf/bin:$PATH"

# The board to use: JTAG cable number as listed by jtagconfig, and the FPGA's
# position in its chain (on the DE10-Standard: HPS = 1, FPGA = 2). Override
# them when more than one board is connected.
export JTAG_CABLE="${JTAG_CABLE:-1}"
export JTAG_DEVICE="${JTAG_DEVICE:-2}"

# Name of cable $JTAG_CABLE, empty if jtagconfig does not list it.
jtag_cable_name() {
    # Never fails: env.sh is sourced by scripts under set -e -o pipefail, and
    # a build must not depend on a board being connected.
    { jtagconfig 2>/dev/null || true; } | sed -n "s/^$JTAG_CABLE) //p"
}

# The default JTAG clock (24 MHz) can corrupt scans on marginal cables and
# wedge the JTAG UART mid-transfer. Only the selected cable is changed;
# jtagd forgets the setting on restart.
if command -v jtagconfig >/dev/null 2>&1; then
    _cable="$(jtag_cable_name)"
    if [ -n "$_cable" ]; then
        jtagconfig --setparam "$_cable" JtagClock 6M >/dev/null 2>&1 \
            || echo "WARNING: could not set the JTAG clock of '$_cable'" >&2
    fi
    unset _cable
fi

# fpga_program SOF FIRMWARE_IMAGE: programs SOF on the selected board. Refuses
# when the firmware image is newer than the .sof (an interrupted build-sw.sh
# would otherwise program the previous firmware); FORCE=1 skips the check.
fpga_program() {
    local sof="$1" fw="$2" cable
    [ -f "$sof" ] || { echo "ERROR: missing $sof. Run scripts/build-hw.sh" >&2; return 1; }
    if [ -f "$fw" ] && [ "$fw" -nt "$sof" ] && [ "${FORCE:-0}" != 1 ]; then
        echo "ERROR: $(basename "$fw") is newer than $(basename "$sof"): the .sof does not" >&2
        echo "       contain the latest firmware. Rerun scripts/build-sw.sh (or" >&2
        echo "       scripts/build-hw.sh), or set FORCE=1 to program it anyway." >&2
        return 1
    fi
    cable="$(jtag_cable_name)"
    [ -n "$cable" ] || { echo "ERROR: JTAG cable $JTAG_CABLE not found (jtagconfig)" >&2; return 1; }
    echo ">> Programming $(basename "$sof") on cable $JTAG_CABLE ($cable), device $JTAG_DEVICE"
    quartus_pgm -c "$JTAG_CABLE" -m JTAG -o "p;$sof@$JTAG_DEVICE"
    echo ">> FPGA configured. Terminal: juart-terminal -c $JTAG_CABLE -d $JTAG_DEVICE -i 0"
}
echo "Quartus environment ready: $ALTERA_ROOT"
