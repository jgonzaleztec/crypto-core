# crypto-core

A RISC-V SoC with cryptographic acceleration, developed at Instituto Tecnológico de Costa Rica. On top of a Chipyard SoC (`CryptoSoCConfig`) it adds:

- **A hardware AES-128 accelerator** written in SystemVerilog and attached as an AXI4-Lite peripheral at `0x10040000`, with a Python reference model and testbenches.
- **12 custom cryptographic instructions** (`xcry.*`: CRC32, CLMUL, SHA-256, AES) in the Rocket Core ALU.
- **Bare-metal firmware**: tests, benchmarks comparing the accelerator, the custom ISA and plain C, and a UART bootloader.

## Where things live

```
crypto-core/
├── hw/aes128/            Standalone AES-128 accelerator
│   ├── rtl/              SystemVerilog RTL (canonical source)
│   ├── tb/               Testbenches (Icarus Verilog)
│   └── model/            Python model + tests (NIST FIPS-197 vectors)
├── fw/                   All firmware (Makefile: make -C fw)
│   ├── common/           startup.S, bootloader.ld (0x80000000), payload.ld (0x80010000)
│   ├── tests/            Bare-metal tests on the SoC (accelerator, ISA, combined benchmark)
│   ├── benchmarks/       AES metrics: accelerator / ISA / plain C × 3 vectors + resultados.txt
│   ├── bootloader/       UART bootloader, sample payload, send_payload.py (host side)
│   ├── ci/               Functional tests for CI, one script per test (*.sh)
│   └── isa-pk/           Instruction tests using printf on the proxy kernel (pk/)
├── chipyard/             Submodule: Chipyard fork (branch crypto-core)
│   └── generators/rocket-chip/   Submodule: rocket-chip fork (branch crypto)
├── fpga/de10-standard/   FPGA port of the SoC; aes-niosv/ is a standalone accelerator test
├── docs/                 GUIDE.md (technical guide), ARCHITECTURE.md, HSM_POC.md (HSM proposal), ROADMAP.md, address_map.txt, tfg_final.pdf
└── scripts/              Setup, simulation, testing and utilities
```

### What this project contributes, and where

| Contribution | Location | Original author |
|---|---|---|
| AES-128 accelerator (RTL, model, testbenches) | `hw/aes128/` | Emilio Alfaro |
| SoC integration: `CryptoSoCConfig`, TL/AXI4 Chisel wrapper, `DigitalTop` line | [jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard/tree/crypto-core), branch `crypto-core` | Carlos Rodríguez |
| `xcry.*` instructions (`ALU.scala`, `IDecode.scala`) | [jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip/tree/crypto), branch `crypto` | Carlos Rodríguez |
| Firmware, benchmarks, bootloader | `fw/` | Carlos Rodríguez |
| FPGA port (DE10-Standard), UART loader | `fpga/` | Jeferson González |

Each fork carries a few commits on top of upstream. `scripts/show-changes.sh` lists exactly which files each one modifies; `-p` prints the full diff.

## Quick start: standalone AES accelerator

Only needs Python 3 and Icarus Verilog (`sudo apt install iverilog`), no Chipyard.

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/test-aes-standalone.sh     # 35 Python tests + 7 RTL testbenches
```

## Full SoC on Chipyard

Requires Ubuntu 22.04/24.04 (or WSL2), [Miniforge](https://github.com/conda-forge/miniforge), about 40 GB of disk and at least 6 GB of RAM plus swap. If you didn't run `conda init`, set `CONDA_ROOT` to the Miniforge install directory.

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/setup-chipyard.sh          # 1-3 h: conda, RISC-V toolchain, CIRCT, Scala precompile
scripts/build-sim.sh               # Verilator simulator for CryptoSoCConfig (~5 min, 5.4 GB peak RAM)
FAST=1 scripts/run-fw.sh fw/tests/aes_accelerator_test.c
scripts/run-tests.sh               # tests + benchmarks in parallel; table in build/fw/summary.txt
```

`run-fw.sh` compiles the program with `fw/common/startup.S`, loads it at `0x80000000`, and shows the UART output. The simulator exits with code 0 when the firmware writes `tohost = 1` (PASS). After `main` returns, `startup.S` spins for 20M iterations to let the UART drain, which takes tens of minutes in Verilator. `FAST=1` (the default in `run-tests.sh`) cuts that to 200k. Measured cycles don't change, because `rdcycle` takes them before the spin.

To only build the firmware: `source chipyard/env.sh && make -C fw` (ELFs go to `build/fw/normal/`).

[`docs/GUIDE.md`](docs/GUIDE.md) covers UART loading with the bootloader, adding peripherals, and every file in detail. [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) has the memory and register maps. [`docs/ROADMAP.md`](docs/ROADMAP.md) describes where the project is going: the SoC as a microcontroller for teaching and as an HSM, with features selected by profiles. [`docs/HSM_POC.md`](docs/HSM_POC.md) proposes the HSM: the crypto-core as the root of trust of a second CPU (secure boot, emulated flash, target provisioning).

## FPGA: DE10-Standard

[`fpga/de10-standard/`](fpga/de10-standard/) runs the design on a Terasic DE10-Standard (Cyclone V SX `5CSXFC6D6F31C6`) at 35 MHz, with Quartus Prime Lite:

- The SoC, in [`fpga/de10-standard/`](fpga/de10-standard/): `CryptoSoCFPGAConfig`, which is `CryptoSoCConfig` with a 128 KB L2 instead of 512 KB, on 88% of the ALMs and 74% of the block RAM. Chipyard's `ChipTop` is used unchanged, so the Rocket drives the AES at `0x10040000` exactly as in simulation; on-chip RAM, a PLL and a UART-to-JTAG bridge replace the simulation harness. A UART loader in the `.sof` takes programs over the JTAG UART (`host/load.py`), so new firmware needs no FPGA build.
- In [`aes-niosv/`](fpga/de10-standard/aes-niosv/), a quick test of the accelerator alone, driven by a Nios V/m from Platform Designer (13% of the device, Quartus only).

Both pass the FIPS-197 vectors and 1000 random vectors on the board. The AES key schedule limits Fmax to ~37 MHz ([#13](https://github.com/jgonzaleztec/crypto-core/issues/13)).

## Results

Cycles to encrypt one AES-128 block with three NIST vectors, as reported in the thesis (`fw/benchmarks/resultados.txt`):

| Implementation | Cipher cycles (CY) | Total cycles incl. MMIO (CYM) |
|---|---|---|
| Accelerator over TileLink | 103–108 | 301–345 |
| Accelerator over AXI4 | 109–119 | 354–394 |
| Custom ISA | ~4,780 | — |
| Plain C | ~146,000 | — |

### Verification of the rebuilt SoC

`scripts/run-tests.sh` on this project's forks (Chipyard `e27c6561` + rocket-chip `55bcad0f`), GCC 13.2, Verilator:

| Implementation | V1 | V2 | V3 | vs. `resultados.txt` |
|---|---|---|---|---|
| AXI4 accelerator (CY / CYM) | 119 / 354 | 110 / 371 | 109 / 394 | identical |
| Custom ISA (CY) | 4,776 | 4,776 | 4,776 | V2: −12 cycles |
| Plain C (CY) | 145,938 | 145,848 | 146,031 | V1: −29, V2: −2 |

All programs pass (`tohost`), except `aes_acelerador_test`. That one has its own 5M-iteration `delay()` and times out after printing PASS; it runs the same code as `aes_acelerador_v2/v3`, which do finish. The ISA and plain-C differences are under 0.03% and come from the newer rocket-chip and compiler. The TileLink variant was not re-measured, since `CryptoSoCConfig` uses AXI4. The `fw/isa-pk/` tests build but have not been run on this SoC yet.

## Scripts

| Script | What it does |
|---|---|
| `setup-chipyard.sh` | Installs Chipyard and the toolchain, with the Ubuntu 24.04 workarounds documented in the script |
| `build-sim.sh` | Builds the Verilator simulator (`CONFIG`, `JOBS`) |
| `run-fw.sh` | Compiles and runs one bare-metal program (`FAST=1`) |
| `run-tests.sh` | Runs tests and benchmarks in parallel and summarizes PASS/FAIL and cycles |
| `test-aes-standalone.sh` | AES Python model + testbenches, without Chipyard |
| `check-rtl-sync.sh` | Checks that `hw/aes128/rtl` and its copy in Chipyard are identical (`--fix` copies) |
| `show-changes.sh` | Shows what this project changes in each fork compared to upstream |
| `run-sim-tests.sh` | Runs the CI tests in `fw/ci/` one by one and prints a PASS/FAIL summary |
| `pack-sim.sh` | Packages the simulator with its libraries and the CI firmware, to run without Chipyard |

## CI

Every PR runs on GitHub Actions, and all five jobs below must pass before merging. By convention, only the repository owner merges into `main`:

- **CI** (a few minutes): AES model and testbenches, RTL sync with Chipyard, and a build of all bare-metal firmware.
- **SoC**, in two jobs. *Build SoC simulator* (about 1 h) installs Chipyard, builds the simulator and the CI firmware, and packages them. *Simulate firmware* (a few minutes) runs the tests in `fw/ci/` one by one and prints a summary. The full flow only runs when the PR touches `chipyard`, `fw/`, `hw/aes128/rtl/` or `scripts/`; otherwise both jobs pass right away.

The CI tests in `fw/ci/` are functional: AES ciphertexts from the accelerator and from the `xcry.aes_*` instructions, SHA-256 digests computed with `xcry.sha256*`, the remaining `xcry.*` instructions against software references, and a UART boot through the bootloader. Each test checks its own results and reports through `tohost`, with progress markers in the scratchpad at `0x08000000`. They don't use the UART, so each takes seconds. The exception is `uart_boot`, which takes several minutes because the simulated UART is slow. Run them locally with `make -C fw ci && scripts/run-sim-tests.sh`. Performance is not checked in CI: the benchmarks in `fw/benchmarks/` are run by hand with `scripts/run-tests.sh`.

## Contributing

Branches, commit conventions, pull requests and reviews are described in [`CONTRIBUTING.md`](CONTRIBUTING.md).

## License

crypto-core is released under the [Apache License 2.0](LICENSE): anyone may use, modify and redistribute it, also commercially, as long as they keep the license and the [`NOTICE`](NOTICE) file, which credits the authors, and mark the files they change. The Instituto Tecnológico de Costa Rica holds the economic rights; the authors keep their moral rights.

Exceptions, listed in `NOTICE`:

- `fw/isa-pk/pk/` comes from riscv-pk and keeps its BSD 3-Clause license.
- The Chipyard and rocket-chip forks (`chipyard/` submodule) keep their own BSD 3-Clause and Apache 2.0 licenses.
- `docs/tfg_final.pdf`, the graduation project report, is not covered: all rights reserved.

Generated RTL and FPGA bitstreams also contain Chipyard and rocket-chip code; distribute them with those licenses too.

## Archived work

Earlier development branches were archived as tags. Check one out with `git checkout archive/<name>` (`git fetch --tags` first if needed).

| Tag | Contents |
|---|---|
| `archive/develop` | State before the accelerator was integrated into Chipyard. |
| `archive/riscv-aes-mmio` | Standalone accelerator, plus a test SoC with an external RISC-V core (submodule `modules/RISC-V-Processor`) and an image-encryption demo (`image_aes_demo.py`) that are **not** in `main`. |
| `archive/rocket-crypto-core` | Custom cryptographic ISA extensions on Rocket Core (CE-1114). |
| `archive/tfg-aes-accelerator` | Accelerator integration over TileLink/AXI4 (OE2). |
| `archive/tfg-oe3-firmware` | Verification firmware, bootloader and metrics (OE3). |

They use the old layout (`riscv-aes-mmio/`, `rocket-crypto-core/`).
