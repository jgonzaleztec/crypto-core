#!/usr/bin/env bash
# Verifies the AES-128 accelerator without Chipyard: Python model + Icarus Verilog testbenches.
# Needs python3 and iverilog. Exits non-zero if any test fails.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
AES=$ROOT/hw/aes128
OUT=$ROOT/build/iverilog
mkdir -p "$OUT"

echo "== Python model"
cd "$AES/model"
python3 -m unittest discover -s tests/datapath_test
python3 -m unittest discover -s tests/register_interface_test

echo "== RTL testbenches"
cd "$AES"
fail=0
for tb in tb/*_tb.sv; do
    n=$(basename "$tb" .sv)
    if ! iverilog -g2012 -o "$OUT/$n.out" rtl/*.sv "$tb"; then
        echo "$n: does not compile"; fail=1; continue
    fi
    (cd "$OUT" && vvp "$n.out" > "$n.log" 2>&1) || true
    pass=$(grep -c PASS "$OUT/$n.log" || true)
    bad=$(grep -c FAIL "$OUT/$n.log" || true)
    printf '%-28s PASS=%-3s FAIL=%s\n' "$n" "$pass" "$bad"
    [ "$bad" -eq 0 ] && [ "$pass" -gt 0 ] || fail=1
done
exit $fail
