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

# The default JTAG clock (24 MHz) can corrupt scans on marginal cables and
# wedge the JTAG UART mid-transfer. jtagd forgets this setting on restart.
if command -v jtagconfig >/dev/null 2>&1; then
    while IFS= read -r cable; do
        jtagconfig --setparam "$cable" JtagClock 6M >/dev/null 2>&1
    done < <(jtagconfig 2>/dev/null | sed -n 's/^[0-9]\+) //p')
fi
echo "Quartus environment ready: $ALTERA_ROOT"
