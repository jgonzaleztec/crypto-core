# crypto-core

SoC RISC-V con aceleración criptográfica, desarrollado en el Instituto Tecnológico de Costa Rica. Sobre un SoC de Chipyard (`CryptoSoCConfig`) se agregan:

- **Un acelerador AES-128 en hardware**, en SystemVerilog, conectado como periférico AXI4-Lite en `0x10040000`. Incluye modelo de referencia en Python y testbenches.
- **12 instrucciones criptográficas personalizadas** (`xcry.*`: CRC32, CLMUL, SHA-256, AES) en la ALU del Rocket Core.
- **Firmware bare-metal**: pruebas, benchmarks que comparan acelerador, ISA y C puro, y un bootloader UART.

## Dónde está cada cosa

```
crypto-core/
├── hw/aes128/            Acelerador AES-128 standalone
│   ├── rtl/              RTL SystemVerilog (fuente canónica)
│   ├── tb/               Testbenches (Icarus Verilog)
│   └── model/            Modelo Python + pruebas (vectores NIST FIPS-197)
├── fw/                   Todo el firmware (Makefile: make -C fw)
│   ├── common/           startup.S, bootloader.ld (0x80000000), payload.ld (0x80010000)
│   ├── tests/            Pruebas bare-metal en el SoC (acelerador, ISA, benchmark combinado)
│   ├── benchmarks/       Métricas AES: acelerador / ISA / C puro × 3 vectores + resultados.txt
│   ├── bootloader/       Bootloader UART, payload de ejemplo, send_payload.py (host)
│   └── isa-pk/           Pruebas de instrucciones con printf sobre el proxy kernel (pk/)
├── chipyard/             Submódulo: fork de Chipyard (rama crypto-core)
│   └── generators/rocket-chip/   Submódulo: fork de rocket-chip (rama crypto)
├── docs/                 GUIDE.md (guía técnica), ARCHITECTURE.md, address_map.txt, tfg_final.pdf
└── scripts/              Instalación, simulación, pruebas y utilidades
```

### Qué aportó el proyecto y dónde vive

| Aporte | Ubicación | Autor original |
|---|---|---|
| Acelerador AES-128 (RTL, modelo, testbenches) | `hw/aes128/` | Emilio Alfaro |
| Integración en el SoC: `CryptoSoCConfig`, wrapper Chisel TL/AXI4, línea en `DigitalTop` | [jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard/tree/crypto-core), rama `crypto-core` | Carlos Rodríguez |
| Instrucciones `xcry.*` (`ALU.scala`, `IDecode.scala`) | [jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip/tree/crypto), rama `crypto` | Carlos Rodríguez |
| Firmware, benchmarks, bootloader | `fw/` | Carlos Rodríguez |

Cada fork tiene **un solo commit** encima de la versión original. `scripts/show-changes.sh` lista exactamente qué archivos se modificaron en cada uno, y con `-p` muestra el diff completo.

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
scripts/build-sim.sh               # simulador Verilator de CryptoSoCConfig (~5 min, 5.4 GB de RAM pico)
FAST=1 scripts/run-fw.sh fw/tests/aes_accelerator_test.c
scripts/run-tests.sh               # pruebas + benchmarks en paralelo; tabla en build/fw/resumen.txt
```

`run-fw.sh` compila el programa con `fw/common/startup.S`, lo carga en `0x80000000` y muestra la salida UART. El simulador termina con código 0 si el firmware escribe `tohost = 1` (PASS). `startup.S` espera 20M iteraciones al final para vaciar la UART, lo que en Verilator toma decenas de minutos. `FAST=1`, que `run-tests.sh` usa por defecto, la reduce a 200k sin afectar los ciclos medidos, porque estos se toman antes con `rdcycle`.

Para solo compilar el firmware: `source chipyard/env.sh && make -C fw` (los ELFs quedan en `build/fw/normal/`).

La carga por UART con el bootloader, cómo agregar periféricos y los detalles de cada archivo están en [`docs/GUIDE.md`](docs/GUIDE.md). El mapa de memoria y de registros está en [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

## Resultados

Ciclos para cifrar un bloque AES-128 con tres vectores NIST, según la tesis (`fw/benchmarks/resultados.txt`):

| Implementación | Ciclos de cifrado (CY) | Ciclos totales con MMIO (CYM) |
|---|---|---|
| Acelerador vía TileLink | 103–108 | 301–345 |
| Acelerador vía AXI4 | 109–119 | 354–394 |
| ISA personalizada | ~4 780 | — |
| C puro | ~146 000 | — |

### Verificación del SoC reconstruido

`scripts/run-tests.sh` sobre los forks de este proyecto (Chipyard `e27c6561` + rocket-chip `55bcad0f`), GCC 13.2 y Verilator:

| Implementación | V1 | V2 | V3 | vs. `resultados.txt` |
|---|---|---|---|---|
| Acelerador AXI4 (CY / CYM) | 119 / 354 | 110 / 371 | 109 / 394 | idéntico |
| ISA personalizada (CY) | 4 776 | 4 776 | 4 776 | V2: −12 ciclos |
| C puro (CY) | 145 938 | 145 848 | 146 031 | V1: −29, V2: −2 |

Todos los programas pasan (`tohost`), excepto `aes_acelerador_test`, que trae su propio `delay()` de 5M iteraciones y agota el tiempo después de imprimir PASS. Es el mismo código que `aes_acelerador_v2/v3`, que sí terminan. Las diferencias de menos del 0.03 % en ISA y C puro se explican por el rocket-chip más reciente y el compilador. La variante TileLink no se volvió a medir porque `CryptoSoCConfig` usa AXI4. Las pruebas de `fw/isa-pk/` compilan, pero todavía no se han ejecutado sobre este SoC.

## Scripts

| Script | Qué hace |
|---|---|
| `setup-chipyard.sh` | Instala Chipyard y el toolchain, con los arreglos para Ubuntu 24.04 documentados en el script |
| `build-sim.sh` | Compila el simulador Verilator (`CONFIG`, `JOBS`) |
| `run-fw.sh` | Compila y corre un programa bare-metal (`FAST=1`) |
| `run-tests.sh` | Corre pruebas y benchmarks en paralelo y resume PASS/FAIL y ciclos |
| `test-aes-standalone.sh` | Modelo Python + testbenches del AES, sin Chipyard |
| `check-rtl-sync.sh` | Verifica que el RTL de `hw/aes128/rtl` y su copia en Chipyard sean idénticos (`--fix` copia) |
| `show-changes.sh` | Muestra el aporte del proyecto en cada fork respecto al original |
| `check-results.sh` | Compara `build/fw/resumen.txt` con los valores esperados de `fw/expected.txt` |

## CI

Cada PR corre en GitHub Actions:

- **CI** (unos minutos, obligatorio para hacer merge): modelo y testbenches del AES, sincronía del RTL con Chipyard, y compilación de todo el firmware bare-metal.
- **SoC** (alrededor de 1 h): instala Chipyard, compila el simulador, corre `aes_accelerator_test`, `aes_isa_v1` y `aes_acelerador_v2`, y exige que los ciclos coincidan con `fw/expected.txt`. Solo hace el trabajo completo cuando el PR toca `chipyard`, `fw/`, `hw/aes128/rtl/` o `scripts/`; en los demás casos pasa de inmediato.

## Ramas históricas

| Rama | Contenido |
|---|---|
| `develop` | Estado previo a la integración del acelerador en Chipyard. |
| `feature/riscv-aes-mmio` | Acelerador standalone, más un SoC de prueba con un procesador RISC-V externo (submódulo `modules/RISC-V-Processor`) y una demo de cifrado de imágenes (`image_aes_demo.py`), que **no** están en `main`. |
| `feature/rocket-crypto-core` | Extensiones ISA criptográficas sobre Rocket Core (CE-1114). |
| `feature/tfg-aes-accelerator` | Integración del acelerador vía TileLink/AXI4 (OE2). |
| `feature/tfg-oe3-firmware` | Firmware de verificación, bootloader y métricas (OE3). |

Estas ramas usan la estructura anterior (`riscv-aes-mmio/`, `rocket-crypto-core/`).
