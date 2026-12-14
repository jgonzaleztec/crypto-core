#!/usr/bin/env bash
# Verifica el acelerador AES-128 sin Chipyard: modelo Python + testbenches Icarus Verilog.
# Requiere python3 e iverilog. Sale con error si alguna prueba falla.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
AES=$ROOT/riscv-aes-mmio/modules/aes_128
OUT=$ROOT/build/iverilog
mkdir -p "$OUT"

echo "== Modelo Python"
cd "$AES/model"
python3 -m unittest discover -s tests/datapath_test
python3 -m unittest discover -s tests/register_interface_test

echo "== Testbenches RTL"
cd "$AES/verilog"
fail=0
for tb in tb/*_tb.sv; do
    n=$(basename "$tb" .sv)
    if ! iverilog -g2012 -o "$OUT/$n.out" src/*.sv "$tb"; then
        echo "$n: no compila"; fail=1; continue
    fi
    (cd "$OUT" && vvp "$n.out" > "$n.log" 2>&1) || true
    pass=$(grep -c PASS "$OUT/$n.log" || true)
    bad=$(grep -c FAIL "$OUT/$n.log" || true)
    printf '%-28s PASS=%-3s FAIL=%s\n' "$n" "$pass" "$bad"
    [ "$bad" -eq 0 ] && [ "$pass" -gt 0 ] || fail=1
done
exit $fail
