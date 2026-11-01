# rocket-crypto-core

A RISC-V SoC built on Chipyard's Rocket Core, extended with a hardware AES-128 accelerator connected via AXI4-Lite and a custom SRAM bank at the boot address. Developed as the TFG at Instituto Tecnológico de Costa Rica (CE-1114, I Semestre 2026).

The project also includes custom ISA cryptographic extensions (CRC32, CLMUL, SHA-256, AES-128) integrated directly into the Rocket Core pipeline from the previous semester.

## Documentation

| Document | Description |
|---|---|
| [docs/README.md](docs/README.md) | Installation, important files, how to add a peripheral, how to run tests |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | SoC overview, memory map, bus hierarchy, AES-128 accelerator design |
