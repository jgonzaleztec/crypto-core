# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A RISC-V SoC with cryptographic acceleration (TEC thesis/TFG, I-2026). The code is spread across three repos, all on GitHub under `jgonzaleztec`:

- **crypto-core** (this repo): the standalone AES-128 accelerator (`riscv-aes-mmio/modules/aes_128/`: SystemVerilog RTL, testbenches, Python reference model), bare-metal firmware and benchmarks (`rocket-crypto-core/tests/crypto/`), docs, and `scripts/`.
- **chipyard/** (submodule, fork branch `crypto-core`): upstream Chipyard plus one project commit. It adds `CryptoSoCConfig`, `AES128Accelerator.scala` (TL/AXI4 wrappers around the SV BlackBox), the `CanHavePeripheryAES128` line in `DigitalTop.scala`, and the AES RTL copy in `generators/chipyard/src/main/resources/vsrc/`.
- **chipyard/generators/rocket-chip** (nested submodule, fork branch `crypto`): upstream rocket-chip plus one commit adding 12 `xcry.*` instructions in `ALU.scala` and `IDecode.scala`.

Docs: `rocket-crypto-core/docs/README.md` (install/usage) and `rocket-crypto-core/docs/ARCHITECTURE.md` (memory map, register map, FSM, ISA). Commit messages use the conventional style, mostly in Spanish (`feat(oe2): ...`, `fix(aes): ...`).

## Commands

```bash
scripts/test-aes-standalone.sh    # Python model (35 tests) + 7 iverilog TBs; no Chipyard needed
scripts/setup-chipyard.sh         # one-time Chipyard install (1-3 h); needs conda/Miniforge
scripts/build-sim.sh              # Verilator sim for CryptoSoCConfig (JOBS=2, CONFIG=...)
scripts/run-fw.sh <prog.c>        # compile with startup.S at 0x80000000, run, log to build/fw/ (FAST=1 recommended)
scripts/run-tests.sh [prog.c ...] # all 11 firmware tests in parallel (FAST=1 default); table in build/fw/resumen.txt
source chipyard/env.sh            # toolchain (riscv64-unknown-elf-*) in an interactive shell
```

The Python tests must run from `model/` with `discover -s tests/<subdir>`; `tests/` has no `__init__.py`. A good TB run has no `FAIL` lines. The FIPS-197 vector is `69c4e0d86a7b0430d8cdb78070b4c55a`.

A sim run exits 0 when firmware writes `tohost = 1`. `startup.S` spins `UART_DRAIN_ITERS` (default 20M) after `main` to drain the UART, which takes tens of minutes in Verilator (~1-2 k cycles/s on WSL). `FAST=1` builds with `-DUART_DRAIN_ITERS=200000`, and cycle counts are unaffected because they're measured before. `metricas/aes_acelerador_test.c` has its own 5M `delay()` and times out after printing PASS; that's expected.

Reference results (verified): AXI4 accelerator CY/CYM V1 119/354, V2 110/371, V3 109/394, identical to `resultados.txt`. ISA ~4776, pure C ~146k, within 0.03% of the thesis numbers.

## Editing the hardware

- A Chisel change in `chipyard/` or `chipyard/generators/rocket-chip` is a commit in that fork (on branch `crypto-core` or `crypto`, then push). After that, commit the updated submodule pointer here, and for rocket-chip also in chipyard.
- **AES RTL lives in two places**: canonical `riscv-aes-mmio/modules/aes_128/verilog/src/` and `chipyard/generators/chipyard/src/main/resources/vsrc/`. They must stay byte-identical.
- The FSM logic is duplicated in `AES128TL` and `AES128AXI4`, so keep both in sync. `WithAES128(useAXI4, useBlackBox)` selects the bus.
- Device-tree binding uses `ResourceAddress(Seq(AddressSet(..)), ResourcePermissions(..))`. The one-argument `ResourceAddress(x)` takes an `Int` hart id, not an address.

## Gotchas

- **Firmware needs `-mcmodel=medany`.** Code links at `0x80000000`; without it, the link fails with `relocation truncated to fit`.
- **Endianness:** AES registers are big-endian (FIPS-197), so firmware must `bswap32` each word written to KEY/DATA.
- AES at `0x10040000`: KEY0-3 `0x00-0x0C`, DATA0-3 `0x10-0x1C`, CTRL `0x20` (start on rising edge of bit 0), STATUS `0x24` (bit 1 = data_ready), OUT0-3 `0x28-0x34`. UART at `0x10020000`.
- UART boot: `python3 send_payload.py payload.elf | <sim> ... bootloader.elf`. The script takes an ELF, objcopies it itself, and writes to stdout; the simulated UART reads stdin. Payloads link with `payload.ld` (`0x80010000`).
- **Chipyard install quirks** (handled by `setup-chipyard.sh`; don't call `build-setup.sh` directly): conda-lock needs Python 3.11; the glibc-mismatch lockfile regeneration is skipped; use minimal submodule init, because `--full` dies on gemmini's dead `ibm/rocc-software` submodule.
- **Interrupted sim builds** can leave `chipyard/.classpath_cache/chipyard.jar` as an empty 22-byte zip ("Could not find chipyard.Generator"). `build-sim.sh` deletes it and builds firrtl with `-j1` first, to avoid a race between sbt assembly and the Generator.
- Scripts find conda via `scripts/lib.sh` (`load_conda`), even when it isn't on PATH.
- Peak RAM for the sim build is ~5.4 GB. Under WSL with less RAM, raise memory and swap in `.wslconfig`.
- `chipyard/` shows `m generators/gemmini` (partially initialized, unused); ignore it.
- Committed binaries: `tests/crypto/metricas/*` (ELFs without extension), `toolchains/.../pk_custom`, `docs/tfg_final.pdf`.
- Branch `feature/riscv-aes-mmio` has an alternative SoC test (`soc_top.sv`, submodule `RISC-V-Processor`) and `image_aes_demo.py` that are not in `main`.
