#!/usr/bin/env bash
# Verifica que el RTL del AES sea idéntico en hw/aes128/rtl/ (fuente canónica)
# y en el fork de Chipyard (resources/vsrc/, la copia que carga el BlackBox).
# Uso: scripts/check-rtl-sync.sh [--fix]   (--fix copia hw/aes128/rtl -> chipyard)
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/hw/aes128/rtl
DST=$ROOT/chipyard/generators/chipyard/src/main/resources/vsrc
[ -d "$DST" ] || { echo "ERROR: falta el submódulo chipyard (git submodule update --init chipyard)" >&2; exit 2; }

bad=0
for f in "$SRC"/*.sv; do
    n=$(basename "$f")
    if ! cmp -s "$f" "$DST/$n"; then
        echo "DIFIERE: $n"; bad=1
        [ "$1" = --fix ] && cp "$f" "$DST/$n"
    fi
done
if [ $bad = 0 ]; then echo "RTL sincronizado ($(ls "$SRC"/*.sv | wc -l) archivos)"; exit 0; fi
if [ "$1" = --fix ]; then
    echo "Copiado. Haga commit en chipyard/ (rama crypto-core) y actualice el submódulo aquí."
else
    exit 1
fi
