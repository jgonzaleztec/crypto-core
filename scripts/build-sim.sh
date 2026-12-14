#!/usr/bin/env bash
# Genera el RTL y compila el simulador Verilator de CryptoSoCConfig.
# Uso: scripts/build-sim.sh            (variables: CONFIG=CryptoSoCConfig, JOBS=2)
# Resultado: chipyard/sims/verilator/simulator-chipyard.harness-$CONFIG
# Memoria pico observada: ~5.4 GB.
set -eo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
CONFIG=${CONFIG:-CryptoSoCConfig}
JOBS=${JOBS:-2}

cd "$ROOT/chipyard"
source "$(conda info --base)/etc/profile.d/conda.sh"
source env.sh

# Si una compilación anterior se interrumpió mientras sbt empaquetaba, el jar
# queda vacío (22 bytes) y make lo da por bueno: "Could not find chipyard.Generator".
JAR=.classpath_cache/chipyard.jar
if [ -f "$JAR" ] && [ "$(stat -c %s "$JAR")" -lt 1000000 ]; then
    echo "Borrando $JAR incompleto"
    rm -f "$JAR" .classpath_cache/zipfstmp*.tmp
fi

cd sims/verilator
# El jar y el FIRRTL se generan en serie: con -jN, make puede lanzar el Generator
# mientras sbt todavía escribe el jar.
make -j1 CONFIG="$CONFIG" firrtl
make -j"$JOBS" CONFIG="$CONFIG"

echo
echo "Simulador: $PWD/simulator-chipyard.harness-$CONFIG"
