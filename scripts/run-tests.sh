#!/usr/bin/env bash
# Corre la batería de firmware en el simulador y resume PASS/FAIL y ciclos.
# Uso: scripts/run-tests.sh [prog.c ...]   (variables: JOBS=4, FAST=1, TIMEOUT=1800)
# Sin argumentos corre los 11 tests de rocket-crypto-core/tests/crypto.
# Requiere scripts/build-sim.sh. Salidas en build/fw/<test>.{elf,log}; resumen en build/fw/resumen.txt.
#
# Con FAST=1 (por defecto) startup.S espera 200k iteraciones en vez de 20M; cada test
# tarda unos 3-10 min en Verilator. aes_acelerador_test tiene además su propio delay()
# de 5M iteraciones y suele agotar el TIMEOUT: su resultado se lee igual en la UART.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
JOBS=${JOBS:-4}
export FAST=${FAST:-1} TIMEOUT=${TIMEOUT:-1800} ROOT
T=rocket-crypto-core/tests/crypto
OUT=$ROOT/build/fw
TESTS=(
  $T/aes_accelerator_test.c $T/aes_isa_test.c
  $T/metricas/aes_acelerador_test.c $T/metricas/aes_acelerador_v2.c $T/metricas/aes_acelerador_v3.c
  $T/metricas/aes_isa_v1.c $T/metricas/aes_isa_v2.c $T/metricas/aes_isa_v3.c
  $T/metricas/aes_cpuro_v1.c $T/metricas/aes_cpuro_v2.c $T/metricas/aes_cpuro_v3.c
)
[ $# -gt 0 ] && TESTS=("$@")
mkdir -p "$OUT"
cd "$ROOT"

run_one() {
    local n; n=$(basename "$1" .c)
    timeout "$TIMEOUT" "$ROOT/scripts/run-fw.sh" "$1" > "$ROOT/build/fw/$n.run" 2>&1
    echo "$? $n"
}
export -f run_one
printf '%s\n' "${TESTS[@]}" | xargs -P "$JOBS" -I{} bash -c 'run_one {}' > "$OUT/rc.txt"

{
    printf '%-22s %-8s %-6s %s\n' TEST TOHOST UART "CICLOS"
    for src in "${TESTS[@]}"; do
        n=$(basename "$src" .c)
        rc=$(awk -v n="$n" '$2==n{print $1}' "$OUT/rc.txt")
        log=$OUT/$n.log
        case "$rc" in 0) th=PASS ;; 124) th=TIMEOUT ;; *) th="FAIL($rc)" ;; esac
        txt=""; [ -f "$log" ] && txt=$(tr -d '\r' < "$log")
        if grep -qx FAIL <<<"$txt"; then uart=FAIL; elif grep -qx PASS <<<"$txt"; then uart=PASS; else uart=-; fi
        cy=$(grep -iE '^(cy|cym):' <<<"$txt" | tr '\n' ' ' || true)
        printf '%-22s %-8s %-6s %s\n' "$n" "$th" "$uart" "$cy"
    done
} | tee "$OUT/resumen.txt"

! grep -qE ' (FAIL|FAIL\([0-9]+\)) ' "$OUT/resumen.txt"
