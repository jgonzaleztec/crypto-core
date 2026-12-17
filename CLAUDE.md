# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A RISC-V SoC with cryptographic acceleration (Instituto Tecnológico de Costa Rica). The code is spread across three repos on GitHub under `jgonzaleztec`:

| Repo / path | Contents |
|---|---|
| `hw/aes128/` | AES-128 accelerator: `rtl/` (canonical SystemVerilog), `tb/` (iverilog testbenches), `model/` (Python reference + unittest) |
| `fw/` | All firmware. `common/` (startup.S, linker scripts), `tests/`, `benchmarks/`, `bootloader/`, `ci/` (functional CI tests, `<test>.c` + `<test>.sh`), `isa-pk/` (printf tests on the proxy kernel, plus `pk/` with the patched `pk.c` and the `pk_custom` binary) |
| `chipyard/` (submodule, fork branch `crypto-core`) | Upstream Chipyard + a few commits: `CryptoSoCConfig` and `CryptoSoCFPGAConfig` (128 KB L2, for the FPGA), `AES128Accelerator.scala` (TL/AXI4 wrappers around the SV BlackBox), `CanHavePeripheryAES128` in `DigitalTop.scala`, and a copy of the RTL in `generators/chipyard/src/main/resources/vsrc/` |
| `chipyard/generators/rocket-chip` (nested submodule, fork branch `crypto`) | Upstream rocket-chip + one commit: 12 `xcry.*` instructions in `ALU.scala` and `IDecode.scala` |
| `fpga/de10-standard/` | Quartus port to the DE10-Standard (Cyclone V 5CSXFC6, 35 MHz): the SoC at the top level (`CryptoSoCFPGAConfig`, ChipTop unchanged + board RTL; the Rocket drives the AES), and `aes-niosv/`, a standalone accelerator test driven by a Nios V/m. Each has its own README and scripts; `scripts/env.sh` is shared |
| `docs/` | `GUIDE.md` (install/usage/files), `ARCHITECTURE.md` (memory map, registers, FSM, ISA), `HSM_POC.md` (proposal: HSM proof of concept, boot chain, work packages), `ROADMAP.md` (the two use cases, microcontroller and HSM; profile-based feature selection; order of work), `address_map.txt`, thesis PDF |

`scripts/show-changes.sh` prints what each fork changes vs upstream.

**Language:** everything new is in **English**: docs, script comments and messages, commit messages, and PR titles/descriptions (conventional style: `feat(sim): ...`, `fix(aes): ...`). Older git history and the original firmware sources (`fw/`, comments and UART strings) are in Spanish; don't translate the benchmark sources, because they must stay unchanged.

**Workflow:** follow `CONTRIBUTING.md`: feature branch `<type>/<slug>` from `main` (protected; PRs only, CI must pass, only the owner merges), Conventional Commits, PR body with Summary + Test plan, merge commits. Changes to the forks go through a PR in the fork first, then a submodule bump here. Update `README.md`, `CLAUDE.md` and `docs/GUIDE.md` in the same PR whenever a change affects how things are built, run or organized. CodeRabbit reviews every non-draft PR automatically (`.coderabbit.yaml`; `@coderabbitai review` asks for another pass).

## Commands

```bash
scripts/test-aes-standalone.sh    # Python model (35 tests) + 7 iverilog TBs; no Chipyard needed
scripts/setup-chipyard.sh         # one-time Chipyard install (1-3 h); needs conda/Miniforge
scripts/build-sim.sh              # Verilator sim for CryptoSoCConfig (JOBS=2, CONFIG=...)
source chipyard/env.sh            # toolchain (riscv64-unknown-elf-*) for interactive use
make -C fw [FAST=1] [tests|benchmarks|bootloader|isa-pk|ci]   # ELFs in build/fw/{normal,fast,ci}/
FAST=1 scripts/run-fw.sh fw/tests/aes_accelerator_test.c   # compile + run one program, log in build/fw/
scripts/run-tests.sh [prog.c ...] # fw/tests/aes_*.c + fw/benchmarks/*.c in parallel; table in build/fw/summary.txt
scripts/check-rtl-sync.sh [--fix] # hw/aes128/rtl vs chipyard vsrc copy
scripts/run-sim-tests.sh [test ...]  # CI tests fw/ci/*.sh one by one + summary (needs make -C fw ci)
fpga/de10-standard/scripts/{gen-rtl,build-sw,build-hw,program}.sh  # SoC on the DE10-Standard (see its README); build-sw.sh = UART loader
fpga/de10-standard/scripts/build-payload.sh prog.c && fpga/de10-standard/host/load.py build/prog.elf  # load + run a program on the board
fpga/de10-standard/tb/run.sh      # Icarus testbenches of the board RTL (axi4_ram, uart_jtag_bridge)
scripts/pack-sim.sh [dir]         # simulator + conda libs (RPATH=$ORIGIN/lib) + fw/ci ELFs, for the CI sim job
```

## CI (GitHub Actions)

- Branch protection on `main` requires all five jobs (3 from `ci.yml`, 2 from `soc.yml`); no approval is required. Only the owner merges to `main`, by convention (a personal repo can't restrict merges to one user without an extra bypass click, so no ruleset enforces it). CodeRabbit is not required.
- `.github/workflows/ci.yml` runs on every PR (~2-3 min): `test-aes-standalone.sh`, `check-rtl-sync.sh`, and `make -C fw tests benchmarks bootloader ci` with apt's `gcc-riscv64-unknown-elf`. That toolchain has no libc, which is why bare-metal firmware links with `-nostdlib -lgcc`. `isa-pk/` needs libc and isn't built in CI.
- `.github/workflows/soc.yml` has two jobs. `build` runs setup-chipyard, build-sim and `make -C fw ci`, then `pack-sim.sh` and uploads the package. `sim` downloads it and runs `run-sim-tests.sh`. Both run on every PR and are required checks, but they skip the work unless the PR touches `chipyard`, `fw/`, `hw/aes128/rtl/`, `scripts/`, or the workflow.
- CI tests (`fw/ci/`): each `<test>.c` has a `<test>.sh` next to it. They are functional only (ciphertexts, SHA-256 digests, instruction outputs); performance is measured by hand with the benchmarks (`run-tests.sh`), never in CI. They check their own results with `CHECK(n, cond)` (`fw/ci/ci.h`), return the failing check number through `tohost`, and write markers to the scratchpad at `0x08000000`; no UART, and `startup.S` is built with `UART_DRAIN_ITERS=1`. `fw/ci/lib.sh` maps a failing exit code back to its `CHECK` line. Only `uart_boot` uses the UART (bootloader + `uart_payload.bin`, driven by `uart_boot.py`); the payload writes the bootloader's `tohost`, whose address the Makefile takes from `bootloader.elf`.

Run the Python tests from `hw/aes128/model` with `discover -s tests/<subdir>`; `tests/` has no `__init__.py`. A good TB run has no `FAIL` lines. The FIPS-197 vector is `69c4e0d86a7b0430d8cdb78070b4c55a`.

A sim run exits 0 when firmware writes `tohost = 1`. `startup.S` spins `UART_DRAIN_ITERS` (default 20M) after `main` to drain the UART, which takes tens of minutes in Verilator (~1-2 k cycles/s on WSL). `FAST=1` builds with `-DUART_DRAIN_ITERS=200000`, and cycle counts are unaffected because they're measured before. `fw/benchmarks/aes_acelerador_test.c` has its own 5M `delay()` and times out after printing PASS; that's expected.

Reference results (verified): AXI4 accelerator CY/CYM V1 119/354, V2 110/371, V3 109/394, identical to `fw/benchmarks/resultados.txt`. ISA ~4776, pure C ~146k, within 0.03% of the thesis. `fw/isa-pk/` builds but has not been run on this SoC yet.

## Editing

- **No absolute paths, ever,** in anything tracked: scripts, Makefiles, Quartus/Platform Designer files, docs, code. Repo paths are relative to the script (`HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"`, then `$HERE/..`) or to the project file (`../gen/...` in a `.qsf`). External tools come from environment variables or the `PATH` (`ALTERA_ROOT`/`QSYS_ROOTDIR`, conda via `scripts/lib.sh`), never from a hard-coded install location. Generated files may contain absolute paths, which is one more reason not to commit them.
- **Hardware (Chisel):** a change in `chipyard/` or its rocket-chip is a commit in that fork (branch `crypto-core` / `crypto`, then push). Afterwards, update the submodule pointer here, and for rocket-chip also in chipyard.
- **AES RTL:** edit `hw/aes128/rtl/`, then `scripts/check-rtl-sync.sh --fix` and commit the copy in the chipyard fork. The two copies must be byte-identical.
- FSM logic is duplicated in `AES128TL` and `AES128AXI4`, so keep both in sync. `WithAES128(useAXI4, useBlackBox)` selects the bus.
- Device-tree binding uses `ResourceAddress(Seq(AddressSet(..)), ResourcePermissions(..))`. The one-argument `ResourceAddress(x)` takes an `Int` hart id.
- **Firmware:** new bare-metal programs go in `fw/tests/` (picked up by the Makefile automatically). Don't refactor `fw/benchmarks/` (v1/v2/v3 duplication, inline UART helpers): at `-O0`, code changes can shift the measured cycles that match the thesis.
- **License:** Apache 2.0, copyright Instituto Tecnológico de Costa Rica (`LICENSE`, `NOTICE`). Third-party code keeps its license: add it next to the code and list it in `NOTICE` (as `fw/isa-pk/pk/`). Don't copy GPL code. `docs/tfg_final.pdf` is excluded.

## Gotchas

- **Firmware needs `-mcmodel=medany`** (code at `0x80000000`); otherwise the link fails with `relocation truncated to fit`.
- **Endianness:** AES registers are big-endian (FIPS-197), so firmware must `bswap32` each word written to KEY/DATA.
- AES at `0x10040000`: KEY0-3 `0x00-0x0C`, DATA0-3 `0x10-0x1C`, CTRL `0x20` (start on rising edge of bit 0), STATUS `0x24` (bit 1 = data_ready), OUT0-3 `0x28-0x34`. UART at `0x10020000`.
- UART boot: `python3 fw/bootloader/send_payload.py payload.elf | <sim> ... bootloader.elf`. The script takes an ELF, objcopies it itself, and writes to stdout; the simulated UART reads stdin. Payloads link with `fw/common/payload.ld` (`0x80010000`).
- **Chipyard install quirks** (handled by `setup-chipyard.sh`; don't call `build-setup.sh` directly): conda-lock needs Python 3.11; the glibc-mismatch lockfile regeneration is skipped; use minimal submodule init, because `--full` dies on gemmini's dead `ibm/rocc-software` submodule; skip `software/spec2026` (SSH-only URL, breaks CI).
- **Interrupted sim builds** can leave `chipyard/.classpath_cache/chipyard.jar` as an empty 22-byte zip ("Could not find chipyard.Generator"). `build-sim.sh` deletes it and builds firrtl with `-j1` first.
- Scripts find conda via `scripts/lib.sh` (`load_conda`): `CONDA_ROOT` (install directory), else `conda` on PATH, else `CONDA_EXE`. Without `conda init`, set `CONDA_ROOT` in the shell profile; CI sets it in `soc.yml`. Peak RAM for the sim build is ~5.4 GB; under WSL, raise memory and swap in `.wslconfig`.
- **FPGA (`fpga/de10-standard/`):** Quartus infers block RAM for `axi4_ram` only with the byte enables unrolled (a `for` loop silently gives flip-flops), and `--update_mif` ignores `$readmemh`, so synthesis initializes it from a `.mif` (`ram_init_file`). Firmware in the `.sof` must set the UART divisor for 35 MHz (the loader does, and the programs it loads inherit it). `gen-rtl.sh` and `build-sw.sh` set `PYTHONNOUSERSITE=1`, because Python packages in `~/.local` break Chipyard's conda environment. The board RAM layout is defined only in `sw/memory.ld` (loader in the first 4 KB, programs from `0x8000_1000`); the board loader (`sw/loader/`) is separate from the simulation bootloader in `fw/bootloader/`. Linker scripts must 8-byte-align `.bss` when start-up code clears it with `sd`: the Rocket traps on misaligned stores.
- `chipyard/` shows `m generators/gemmini` (partially initialized, unused); ignore it.
- Old development branches are archived as tags `archive/*` (the branches were deleted); they use the old layout (`riscv-aes-mmio/`, `rocket-crypto-core/`). `archive/riscv-aes-mmio` has 2 commits not in `main`. PR head branches are not deleted automatically on merge (the owner decides); the forks' default branches are `crypto-core` (chipyard) and `crypto` (rocket-chip).
