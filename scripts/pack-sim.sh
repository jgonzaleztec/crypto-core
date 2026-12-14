#!/usr/bin/env bash
# Packages the simulator so it runs without Chipyard or conda (used to split the
# CI into a build job and a simulation job).
# Usage: scripts/pack-sim.sh [outdir=build/sim-pkg]     (env: CONFIG=CryptoSoCConfig)
# Needs scripts/build-sim.sh, `make -C fw ci` and patchelf (apt install patchelf). Result:
#   <outdir>/simulator-chipyard.harness-$CONFIG
#   <outdir>/lib/       shared libraries it loads from chipyard/.conda-env
#   <outdir>/fw-ci/     CI test firmware (build/fw/ci)
# Run the tests with: SIM=<outdir>/simulator-... FW_CI=<outdir>/fw-ci scripts/run-sim-tests.sh
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
OUT=$(realpath -m "${1:-$ROOT/build/sim-pkg}")
SIM=$ROOT/chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG

[ -x "$SIM" ] || { echo "ERROR: $SIM not found (run scripts/build-sim.sh)" >&2; exit 1; }
[ -d "$ROOT/build/fw/ci" ] || { echo "ERROR: build/fw/ci not found (run make -C fw ci)" >&2; exit 1; }
command -v patchelf >/dev/null || { echo "ERROR: patchelf not found (apt install patchelf)" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$OUT/lib"
cp "$SIM" "$OUT/"
cp -r "$ROOT/build/fw/ci" "$OUT/fw-ci"

# Only the libraries that come from the conda environment; system ones (libc, libm)
# exist on any Ubuntu runner.
# libriscv.so carries ~170 MB of debug info: strip it.
ldd "$SIM" | awk '$3 ~ /\.conda-env\// {print $3}' | while read -r lib; do
    cp -L "$lib" "$OUT/lib/"
    chmod u+w "$OUT/lib/$(basename "$lib")"
    strip --strip-debug "$OUT/lib/$(basename "$lib")"
done

# The binary's RPATH points to the absolute path of the conda environment, and RPATH
# wins over LD_LIBRARY_PATH: make it look in lib/ next to itself instead.
BIN=$OUT/$(basename "$SIM")
patchelf --set-rpath '$ORIGIN/lib' "$BIN"
if ldd "$BIN" | grep -qE "not found|\.conda-env"; then
    echo "ERROR: the packaged simulator does not resolve its libraries from lib/:" >&2
    ldd "$BIN" >&2
    exit 1
fi

echo "Packaged in $OUT:"
ls -la "$OUT" "$OUT/lib" | sed 's/^/  /'
du -sh "$OUT" | sed 's/^/  /'
