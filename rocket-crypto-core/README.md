# rocket-crypto-core

A RISC-V SoC built on Chipyard's Rocket Core, extended with a hardware AES-128 accelerator connected via AXI4-Lite and a custom SRAM bank at the boot address. Developed as the TFG at Instituto Tecnológico de Costa Rica (CE-1114, I Semestre 2026).

The project also includes custom ISA cryptographic extensions (CRC32, CLMUL, SHA-256, AES-128) integrated directly into the Rocket Core pipeline from the previous semester.

## Documentation

| Document | Description |
|---|---|
| [docs/README.md](docs/README.md) | Installation, important files, how to add a peripheral, how to run tests |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | SoC overview, memory map, bus hierarchy, AES-128 accelerator design |

## Where the code lives

| What | Location |
|---|---|
| SoC config, AES peripheral (Chisel), AES RTL copy | `chipyard/` submodule, branch `crypto-core` ([jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard/tree/crypto-core)) |
| Custom ISA (ALU, IDecode) | `chipyard/generators/rocket-chip`, branch `crypto` ([jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip/tree/crypto)) |
| Firmware, bootloader, benchmarks | `tests/crypto/` (this directory) |
| Modified proxy kernel | `toolchains/riscv-tools/riscv-pk/` |
