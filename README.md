# crypto-core

SoC RISC-V con aceleración criptográfica, desarrollado en el Instituto Tecnológico de Costa Rica. El repositorio reúne dos líneas de trabajo que convergieron en un mismo SoC basado en Chipyard:

1. **Acelerador AES-128 en hardware** (`riscv-aes-mmio/`): diseño en SystemVerilog de un núcleo AES-128 con interfaz de registros MMIO, más un modelo de referencia en Python. Se verifica de forma independiente con Icarus Verilog y `unittest`.
2. **Rocket Core criptográfico** (`chipyard/` + `rocket-crypto-core/`): SoC Chipyard (`CryptoSoCConfig`) con un Rocket Core RV64GC que tiene 12 instrucciones criptográficas personalizadas (CRC32, CLMUL, SHA-256, AES), el acelerador AES-128 como periférico AXI4-Lite en `0x10040000`, un bootloader UART y el firmware de pruebas y métricas.

El estado final corresponde al TFG del I Semestre 2026. El informe está en [`rocket-crypto-core/docs/tfg_final.pdf`](rocket-crypto-core/docs/tfg_final.pdf).

## Estructura

```
crypto-core/
├── chipyard/                       # Submódulo: fork de Chipyard, rama crypto-core
│   └── generators/rocket-chip/     #   Submódulo: fork de rocket-chip, rama crypto (ISA xcry.*)
├── riscv-aes-mmio/modules/aes_128/ # Acelerador AES-128 standalone
│   ├── model/{src,tests}/          #   Modelo Python + pruebas (vectores NIST FIPS-197)
│   └── verilog/{src,tb}/           #   RTL SystemVerilog (fuente canónica) + testbenches
├── rocket-crypto-core/
│   ├── docs/                       #   Instalación/uso, ARCHITECTURE.md, informe PDF
│   ├── tests/crypto/               #   Firmware bare-metal, bootloader, métricas
│   └── toolchains/riscv-tools/     #   riscv-pk modificado
├── scripts/                        # setup-chipyard, build-sim, run-fw, test-aes-standalone
└── address_map.txt                 # Mapa de memoria de CryptoSoCConfig
```

### Repositorios

| Repo | Rama | Contenido |
|---|---|---|
| [jgonzaleztec/crypto-core](https://github.com/jgonzaleztec/crypto-core) | `main` | Este repositorio |
| [jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard/tree/crypto-core) | `crypto-core` | Chipyard + `CryptoSoCConfig`, periférico AES (Chisel) y copia del RTL |
| [jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip/tree/crypto) | `crypto` | Rocket Core con las instrucciones `xcry.*` (`ALU.scala`, `IDecode.scala`) |

Cada fork tiene los cambios del proyecto como commits encima de la versión original, así que `git log`/`git show` en cada rama muestra exactamente qué se modificó.

## Inicio rápido: acelerador AES standalone

Requiere solo Python 3 e Icarus Verilog (`sudo apt install iverilog`); no necesita Chipyard.

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/test-aes-standalone.sh     # 35 pruebas Python + 7 testbenches RTL
```

## SoC completo en Chipyard

Requiere Ubuntu 22.04/24.04 (o WSL2), [Miniforge](https://github.com/conda-forge/miniforge), unos 40 GB de disco y al menos 6 GB de RAM con swap.

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/setup-chipyard.sh          # 1-3 h: conda, toolchain RISC-V, CIRCT, precompilación Scala
scripts/build-sim.sh               # simulador Verilator de CryptoSoCConfig
FAST=1 scripts/run-fw.sh rocket-crypto-core/tests/crypto/aes_accelerator_test.c
scripts/run-tests.sh               # los 11 tests en paralelo + tabla resumen (build/fw/resumen.txt)
```

`run-fw.sh` compila el programa con `startup.S`, lo carga en `0x80000000` y muestra la salida UART. El simulador termina con código 0 si el firmware escribe `tohost = 1` (PASS). `startup.S` espera 20M iteraciones al final para vaciar la UART, lo que en Verilator toma decenas de minutos; `FAST=1` (por defecto en `run-tests.sh`) la reduce a 200k sin afectar los ciclos medidos, que se toman antes con `rdcycle`. Los detalles, la carga por UART con el bootloader y cómo agregar periféricos están en [`rocket-crypto-core/docs/README.md`](rocket-crypto-core/docs/README.md).

## Resultados

Ciclos para cifrar un bloque AES-128 con tres vectores NIST (`rocket-crypto-core/tests/crypto/metricas/resultados.txt`):

| Implementación | Ciclos de cifrado (CY) | Ciclos totales con MMIO (CYM) |
|---|---|---|
| Acelerador vía TileLink | 103–108 | 301–345 |
| Acelerador vía AXI4 | 109–119 | 354–394 |
| ISA personalizada | ~4 780 | — |
| C puro | ~146 000 | — |

### Verificación del SoC reconstruido

`scripts/run-tests.sh` sobre Chipyard `e27c6561` + rocket-chip `55bcad0f` (los forks de este proyecto), GCC 13.2, Verilator:

| Implementación | V1 | V2 | V3 | vs. `resultados.txt` |
|---|---|---|---|---|
| Acelerador AXI4 (CY / CYM) | 119 / 354 | 110 / 371 | 109 / 394 | idéntico |
| ISA personalizada (CY) | 4 776 | 4 776 | 4 776 | V2: −12 ciclos |
| C puro (CY) | 145 938 | 145 848 | 146 031 | V1: −29, V2: −2 |

Los 11 tests pasan (`tohost`), menos `aes_acelerador_test`, que trae su propio `delay()` de 5M iteraciones y agota el tiempo después de imprimir PASS (es el mismo código que `aes_acelerador_v2/v3`). Las diferencias de menos del 0.03 % en ISA y C puro se explican por el rocket-chip más reciente y el compilador. La variante TileLink no se volvió a medir porque `CryptoSoCConfig` usa AXI4.

## Documentación

| Documento | Contenido |
|---|---|
| [`rocket-crypto-core/docs/README.md`](rocket-crypto-core/docs/README.md) | Instalación, archivos importantes, cómo agregar un periférico, cómo correr pruebas |
| [`rocket-crypto-core/docs/ARCHITECTURE.md`](rocket-crypto-core/docs/ARCHITECTURE.md) | Mapa de memoria, jerarquía de buses, registros del acelerador, FSM, extensiones ISA |
| [`riscv-aes-mmio/modules/aes_128/README.md`](riscv-aes-mmio/modules/aes_128/README.md) | Acelerador standalone |
| [`rocket-crypto-core/docs/tfg_final.pdf`](rocket-crypto-core/docs/tfg_final.pdf) | Informe final del TFG |

## Ramas históricas

| Rama | Contenido |
|---|---|
| `develop` | Estado previo a la integración del acelerador en Chipyard. |
| `feature/riscv-aes-mmio` | Acelerador standalone, más un SoC de prueba con un procesador RISC-V externo (submódulo `modules/RISC-V-Processor`) y una demo de cifrado de imágenes (`image_aes_demo.py`), que **no** están en `main`. |
| `feature/rocket-crypto-core` | Extensiones ISA criptográficas sobre Rocket Core (CE-1114). |
| `feature/tfg-aes-accelerator` | Integración del acelerador vía TileLink/AXI4 (OE2). |
| `feature/tfg-oe3-firmware` | Firmware de verificación, bootloader y métricas (OE3). |
