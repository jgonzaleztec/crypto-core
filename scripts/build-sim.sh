#!/usr/bin/env bash
# Generates the RTL and builds the Verilator simulator for CryptoSoCConfig.
# Usage: scripts/build-sim.sh          (env: CONFIG=CryptoSoCConfig, JOBS=2)
# Output: chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG
# Observed peak memory: ~5.4 GB.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
JOBS=${JOBS:-2}

cd "$ROOT/chipyard"
source "$ROOT/scripts/lib.sh"
load_conda
source env.sh

# If a previous build was interrupted while sbt was packaging, the jar is left
# empty (22 bytes) and make treats it as up to date: "Could not find chipyard.Generator".
JAR=.classpath_cache/chipyard.jar
if [ -f "$JAR" ] && [ "$(stat -c %s "$JAR")" -lt 1000000 ]; then
    echo "Removing incomplete $JAR"
    rm -f "$JAR" .classpath_cache/zipfstmp*.tmp
fi

cd sims/verilator
# Build the jar and FIRRTL serially: with -jN, make may start the Generator while
# sbt is still writing the jar.
make -j1 CONFIG="$CONFIG" firrtl
make -j"$JOBS" CONFIG="$CONFIG"

echo
echo "Simulator: $PWD/simulator-chipyard.harness-$CONFIG"
