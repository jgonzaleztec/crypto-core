#!/usr/bin/env bash
# Checks that the AES RTL is identical in hw/aes128/rtl/ (canonical source) and in
# the Chipyard fork (resources/vsrc/, the copy the BlackBox loads).
# Usage: scripts/check-rtl-sync.sh [--fix]   (--fix copies hw/aes128/rtl -> chipyard)
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/hw/aes128/rtl
DST=$ROOT/chipyard/generators/chipyard/src/main/resources/vsrc
[ -d "$DST" ] || { echo "ERROR: chipyard submodule missing (git submodule update --init chipyard)" >&2; exit 2; }

bad=0
for f in "$SRC"/*.sv; do
    n=$(basename "$f")
    if ! cmp -s "$f" "$DST/$n"; then
        echo "DIFFERS: $n"; bad=1
        [ "$1" = --fix ] && cp "$f" "$DST/$n"
    fi
done
if [ $bad = 0 ]; then echo "RTL in sync ($(ls "$SRC"/*.sv | wc -l) files)"; exit 0; fi
if [ "$1" = --fix ]; then
    echo "Copied. Commit in chipyard/ (branch crypto-core) and update the submodule here."
else
    exit 1
fi
