# crypto-core — technical guide

A RISC-V SoC built on top of Chipyard's Rocket Core, extended with a hardware AES-128 accelerator connected via AXI4-Lite, a custom SRAM bank at the boot address, and a UART-based bootloader for loading firmware at runtime. Developed at Instituto Tecnológico de Costa Rica.

---

## Table of contents

- [Installation](#installation)
- [Important files](#important-files)
- [How to add a peripheral](#how-to-add-a-peripheral)
- [How to run tests](#how-to-run-tests)

---

## Installation

Chipyard is included as a git submodule (`chipyard/`, branch `crypto-core` of
[jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard)). That fork already contains every
change this project needs, and its `generators/rocket-chip` submodule points to
[jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip) (branch `crypto`, custom ISA). Nothing has to be copied by hand.

**Prerequisites:** Ubuntu 22.04/24.04 (or WSL2), `git`, `conda` ([Miniforge](https://github.com/conda-forge/miniforge)), ~40 GB of disk and ≥ 6 GB of RAM (plus swap; the peak observed while building the simulator is 5.4 GB). The scripts find conda through `CONDA_ROOT` (the Miniforge install directory), `conda` on the `PATH`, or `CONDA_EXE`; without `conda init`, add `export CONDA_ROOT=<miniforge prefix>` to your shell profile.

### Step 1 — Clone and install Chipyard

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/setup-chipyard.sh        # 1-3 h the first time
```

`setup-chipyard.sh` initializes the submodule and runs Chipyard's `build-setup.sh riscv-tools` (without FireSim/FireMarshal), with workarounds needed on Ubuntu 24.04, recent conda versions and machines without a GitHub SSH key: `conda-lock` runs under Python 3.11, the official lockfile is used as is (no regeneration for glibc 2.39), only the minimal set of Chipyard submodules is initialized (Gemmini's `ibm/rocc-software` submodule no longer exists), and `software/spec2026` is skipped (SSH-only URL, unused). The script comments explain each one.

Every new shell that uses the toolchain needs:

```bash
source chipyard/env.sh
```

### Step 2 — Build the simulator

```bash
scripts/build-sim.sh             # JOBS=2 by default; CONFIG=CryptoSoCConfig
```

This compiles the SoC hardware description (Chisel → FIRRTL → Verilog → C++ via Verilator) and links the cycle-accurate simulator. The binary ends up at:

```
chipyard/sims/verilator/simulator-chipyard.harness-CryptoSoCConfig
```

The generated memory map and device tree are in `chipyard/sims/verilator/generated-src/chipyard.harness.TestHarness.CryptoSoCConfig/` (`*.chisel.log`, `*.dts`).
---

## Important files

### SoC configuration

| File | Description |
|---|---|
| `chipyard/generators/chipyard/src/main/scala/config/CryptoSoCConfig.scala` | Top-level SoC configuration class. Selects the Rocket Core variant, enables the AES peripheral via `WithAES128`, and sets the default MMIO port. |
| `CryptoSoCFPGAConfig` (same file) | `CryptoSoCConfig` with a 128 KB L2 instead of the default 512 KB, so it fits the DE10-Standard's block RAM. Used by `fpga/de10-standard/` (see its README for the board flow). |
| `chipyard/generators/chipyard/src/main/scala/config/AES128Accelerator.scala` | Full Chisel definition of the AES-128 peripheral. Contains the AXI4 wrapper (`AES128AXI4`), the TileLink wrapper (`AES128TL`), the `CanHavePeripheryAES128` trait for SoC integration, and the `WithAES128` config fragment. |

### Hardware sources (SystemVerilog)

These files implement the AES-128 datapath in synthesizable RTL. The canonical sources are in `hw/aes128/rtl/`. Chipyard uses an identical copy in `chipyard/generators/chipyard/src/main/resources/vsrc/`, which the BlackBox loads with `addResource`. When you change the RTL, update both.

| File | Description |
|---|---|
| `AES128RegisterInterface.sv` | Top-level register interface and 3-state FSM (IDLE / RUNNING / DONE). Drives the MMIO register map. |
| `AES128Core.sv` | 10-round AES encryption core. Instantiates the datapath and key schedule. |
| `AES128KeySchedule.sv` | AES-128 key expansion: generates all 11 round keys from the 128-bit master key. |
| `AESDatapath.sv` | Datapath for one AES round: SubBytes → ShiftRows → MixColumns → AddRoundKey. |
| `SubBytes.sv` | S-box substitution via a lookup table. |
| `ShiftRows.sv` | Row permutation of the 4×4 state matrix. |
| `MixColumns.sv` | GF(2⁸) column mixing. |
| `AddRoundKey.sv` | XOR of state with the current round key. |

### Modified Rocket Core (ISA extensions)

These files were modified during CE-1114 (previous semester) to add 12 custom cryptographic instructions directly to the processor pipeline. They live in the `crypto` branch of the rocket-chip fork (`chipyard/generators/rocket-chip`); `git -C chipyard/generators/rocket-chip show crypto` shows the full diff against upstream.

| File | Description |
|---|---|
| `.../rocket-chip/src/main/scala/rocket/ALU.scala` | ALU extended with 12 new function codes (CRC32, CLMUL, SHA-256, AES). |
| `.../rocket-chip/src/main/scala/rocket/IDecode.scala` | Instruction decoder with 12 new decode table entries for the custom opcodes. |

### Firmware and tests

| File | Description |
|---|---|
| `fw/common/startup.S` | Bare-metal entry point. Initializes the stack pointer, calls `main`, waits for the UART TX buffer to drain, then signals the result to Verilator via the `tohost` mechanism. |
| `fw/bootloader/bootloader.c` | UART bootloader for simulation. Receives a binary payload over UART and jumps to it at `0x80010000`. See [How to run tests](#how-to-run-tests). The board has its own loader, with CRC-checked frames: `fpga/de10-standard/sw/loader/` (see that README). |
| `fw/common/bootloader.ld` | Linker script for the bootloader. Places code at `0x80000000` (boot address). |
| `fw/common/payload.ld` | Linker script for UART-loaded payloads. Places code at `0x80010000`. |
| `fw/bootloader/send_payload.py` | Takes a payload ELF, converts it to a raw binary with `objcopy`, and writes the bootloader protocol (sync, size, bytes) to stdout, to be piped into the simulator. |
| `fw/tests/aes_accelerator_test.c` | Full AES-128 accelerator test: loads key + plaintext, triggers encryption, reads ciphertext, compares against NIST FIPS-197 vectors. |
| `fw/benchmarks/` | Performance benchmarks for four implementations (TileLink accelerator, AXI4 accelerator, custom ISA, pure C). Results in `fw/benchmarks/resultados.txt`. |

### Python model

| File | Description |
|---|---|
| `hw/aes128/model/src/` | Cycle-accurate Python model of the AES register interface. Used to validate the RTL before hardware integration. |
| `hw/aes128/model/tests/` | Unit tests for the Python model (datapath and register interface). |

---

## How to add a peripheral

Adding a new MMIO peripheral to this SoC follows the same pattern used by `AES128Accelerator.scala`. The steps below add a peripheral connected via AXI4-Lite; the TileLink variant is identical except for the node type.

### Step 1 — Write the Chisel wrapper

Create a new file in `chipyard/generators/chipyard/src/main/scala/config/`, e.g. `MyPeripheral.scala`:

```scala
package chipyard

import chisel3._
import chisel3.util._
import freechips.rocketchip.subsystem.{BaseSubsystem, PBUS}
import org.chipsalliance.cde.config.{Parameters, Field, Config}
import freechips.rocketchip.diplomacy._
import freechips.rocketchip.amba.axi4._

// Parameters
case class MyPeriphParams(address: BigInt = 0x10050000)
case object MyPeriphKey extends Field[Option[MyPeriphParams]](None)

// AXI4 wrapper
class MyPeriphAXI4(params: MyPeriphParams, beatBytes: Int)(implicit p: Parameters)
    extends ClockSinkDomain(ClockSinkParameters())(p) {

  val node = AXI4RegisterNode(AddressSet(params.address, 0x3F), beatBytes = beatBytes)

  override lazy val module = new Impl
  class Impl extends super.Impl {
    withClockAndReset(clock, reset) {
      val myReg = RegInit(0.U(32.W))
      node.regmap(
        0x00 -> Seq(RegField(32, myReg))
      )
    }
  }
}

// SoC trait
trait CanHavePeripheryMyPeriph { this: BaseSubsystem =>
  val pbus = locateTLBusWrapper(PBUS)
  val myPeriph = p(MyPeriphKey) map { params =>
    val periph = LazyModule(new MyPeriphAXI4(params, pbus.beatBytes)(p))
    periph.clockNode := pbus.fixedClockNode
    pbus.coupleTo("myperiph") {
      periph.node :=
      AXI4Buffer() :=
      TLToAXI4() :=
      TLFragmenter(pbus.beatBytes, pbus.blockBytes, holdFirstDeny = true) := _
    }
    periph
  }
}

// Config fragment
class WithMyPeriph extends Config((site, here, up) => {
  case MyPeriphKey => Some(MyPeriphParams())
})
```

### Step 2 — Add the trait to the SoC top

In Chipyard, the SoC top-level class mixes in peripheral traits. Add yours to `chipyard/generators/chipyard/src/main/scala/DigitalTop.scala`, next to `CanHavePeripheryAES128`:

```scala
class DigitalTop(implicit p: Parameters)
    extends ChipyardSystem
    with CanHavePeripheryMyPeriph   // ← add this line
    ...
```

### Step 3 — Enable the peripheral in the config

Add `WithMyPeriph` to `CryptoSoCConfig.scala`:

```scala
class CryptoSoCConfig extends Config(
  new WithMyPeriph ++               // ← add this line
  new WithAES128(useAXI4=true, useBlackBox=true) ++
  new freechips.rocketchip.subsystem.WithDefaultMMIOPort ++
  new freechips.rocketchip.rocket.WithNHugeCores(1) ++
  new chipyard.config.AbstractConfig)
```

### Step 4 — Rebuild the simulator

```bash
make -C chipyard/sims/verilator clean CONFIG=CryptoSoCConfig
scripts/build-sim.sh
```

Commit the change in the `chipyard` submodule (branch `crypto-core`) and then update the submodule pointer in this repository.

### Step 5 — Access the peripheral from firmware

Read and write the peripheral's registers via MMIO in bare-metal C:

```c
#define MY_PERIPH_BASE 0x10050000UL
#define MY_REG (*(volatile uint32_t *)(MY_PERIPH_BASE + 0x00))

MY_REG = 0xDEADBEEF;   // write
uint32_t val = MY_REG; // read
```

---

## How to run tests

There are two fundamentally different ways to run firmware on the simulated SoC. Choose based on whether you want a fast edit-compile-run cycle or a more realistic boot flow.

---

### Mode 1 — Code burned directly in SRAM (static load)

In this mode, the test binary is loaded into simulated SRAM by Verilator at startup and execution begins immediately at `0x80000000`. There is no bootloader involved; the simulator maps the ELF into memory before the first clock cycle.

This is the fastest mode for iterating on tests.

The quickest way is `scripts/run-fw.sh`, which compiles the program together with `startup.S`, links it at `0x80000000` with `bootloader.ld`, and runs it:

```bash
FAST=1 scripts/run-fw.sh fw/tests/aes_accelerator_test.c
# ELF and UART output in build/fw/aes_accelerator_test.{elf,log}

scripts/run-tests.sh            # all 11 tests, 4 in parallel; summary in build/fw/summary.txt
```

`FAST=1` compiles `startup.S` with `-DUART_DRAIN_ITERS=200000` instead of the default 20M-iteration UART drain delay, which brings each run down from tens of minutes to a few minutes in Verilator. The delay runs after `main` returns, so the cycle counts measured with `rdcycle` are unaffected. `run-tests.sh` uses `FAST=1` by default.

Equivalent manual commands (after `source chipyard/env.sh`):

```bash
make -C fw                      # every program -> build/fw/normal/ (FAST=1 -> build/fw/fast/)
chipyard/sims/verilator/simulator-chipyard.harness-CryptoSoCConfig \
  +permissive +max-cycles=200000000 +permissive-off build/fw/normal/aes_accelerator_test.elf
```

`fw/Makefile` uses `-O0 -static -nostartfiles -mcmodel=medany -march=rv64gc -mabi=lp64d`, `fw/common/startup.S`, and `fw/common/bootloader.ld`.

`-mcmodel=medany` is required: the code lives at `0x80000000`, out of reach of the default `medlow` model (the link fails with `relocation truncated to fit: R_RISCV_HI20`).

The simulator runs until `startup.S` writes to the `tohost` symbol. A value of `1` means pass (the simulator exits with code 0); any other value encodes the failing test number.

**UART output** appears directly in the simulator's stdout. The `startup.S` entry point includes a busy-wait delay after `main` returns to ensure all UART bytes finish transmitting before `tohost` is written — without this delay, the simulator exits before the last bytes leave the TX FIFO. The delay is 20M loop iterations by default (`UART_DRAIN_ITERS`), which in Verilator takes tens of minutes even though the program prints its result much earlier; use `FAST=1` (see above) for simulation.

---

### CI tests (`fw/ci/`)

The CI runs a separate set of small functional tests instead of the benchmarks above: they check that results are correct, not how many cycles they take. Each `fw/ci/<test>.c` has a `fw/ci/<test>.sh` next to it that runs it, and `scripts/run-sim-tests.sh` runs them one by one and prints a PASS/FAIL summary:

```bash
make -C fw ci                         # ELFs in build/fw/ci/
scripts/run-sim-tests.sh              # all tests; logs in build/sim-tests/
scripts/run-sim-tests.sh aes_isa      # just one (or fw/ci/aes_isa.sh)
```

| Test | What it checks |
|---|---|
| `aes_accel` | AXI4-Lite accelerator: done flag and ciphertext for three NIST vectors |
| `aes_isa` | `xcry.aes_*` instructions: key expansion and ciphertext for the same three vectors |
| `sha256` | Full SHA-256 with the `xcry.sha256*` instructions: digests of the FIPS 180-2 vectors (empty, `"abc"`, two-block message) |
| `xcry_misc` | `xcry.crc32`, `xcry.clmul` and the six SHA-256 instructions, one by one, against software references |
| `xcry_hazard` | The single-source `xcry.*` instructions when `rs1` was written several instructions earlier (operand latching in the pipeline) |
| `uart_boot` | The bootloader receives a payload over the UART and runs it |

These tests don't print anything. They check their own results with `CHECK(n, cond)` from `fw/ci/ci.h` and return the number of the failing check through `tohost`. The simulator prints `*** FAILED *** (exit code = n)` and the test script shows the matching `CHECK` line. They also leave markers in the scratchpad at `0x08000000` (status and last check), which you can inspect in the waveform. Without the UART and its drain delay (`startup.S` is built with `UART_DRAIN_ITERS=1`), each test takes seconds.

`uart_boot` is the only test that loads code through the UART. `fw/ci/uart_boot.py` runs the simulator with `bootloader.elf`, waits for the bootloader's acks, and sends `uart_payload.bin`. The payload writes the bootloader's `tohost` itself; the Makefile takes its address from `bootloader.elf`. The simulated UART needs tens of thousands of cycles per byte, so this test takes several minutes.

In GitHub Actions the simulator is built in one job and the tests run in another. `scripts/pack-sim.sh` packages the simulator, the libraries it loads from the conda environment (with its `RPATH` set to `$ORIGIN/lib`), and the CI firmware; `run-sim-tests.sh` takes them through `SIM` and `FW_CI`.

Performance is not checked in CI. To measure cycles, run the benchmarks with `scripts/run-tests.sh` as described above.

---

### Mode 2 — UART transfer (bootloader + `send_payload.py`)

In this mode, the simulator starts running the **bootloader** (burned at `0x80000000`). The bootloader waits on UART for a payload binary, copies it to `0x80010000`, then jumps to it. The payload is sent from the host using `send_payload.py`.

This mode tests the full boot flow, including UART communication, and allows you to send new payloads to a running simulator without restarting it.

**Step 1 — Build the bootloader** (linked at `0x80000000`) **and the payload** (linked at `0x80010000` with `payload.ld`):

```bash
source chipyard/env.sh
make -C fw bootloader           # build/fw/normal/{bootloader,hello_payload}.elf
```

**Step 2 — Run the bootloader and pipe the payload into the UART:**

The simulated UART reads from the simulator's stdin. `send_payload.py` takes the payload **ELF**, converts it to a raw binary with `objcopy` (into `/tmp/payload.bin`), waits 5 s for the bootloader to start, and writes the protocol to stdout:

```bash
python3 fw/bootloader/send_payload.py build/fw/normal/hello_payload.elf | \
  chipyard/sims/verilator/simulator-chipyard.harness-CryptoSoCConfig \
  +permissive +max-cycles=500000000 +permissive-off build/fw/normal/bootloader.elf
```

`send_payload.py` sends sync byte `0xAA`, then the payload size as a 4-byte little-endian integer, then the raw binary. The bootloader ACKs each stage with a `1` byte over UART:

```
Host → 0xAA                 # sync
Boot → '1'                  # sync received
Host → [size: 4 bytes LE]   # payload size
Host → [payload bytes]      # raw binary
Boot → '1'                  # received, jumping to 0x80010000
```

The bootloader then executes `((void(*)(void))0x80010000)()` and the payload runs.

---

### Measuring performance

The benchmark tests in `fw/benchmarks/` use the `rdcycle` CSR to count clock cycles:

```c
static inline uint64_t rdcycle64(void) {
    uint64_t cycles;
    asm volatile ("rdcycle %0" : "=r"(cycles));
    return cycles;
}

uint64_t t0 = rdcycle64();
// ... operation under test ...
uint64_t cy = rdcycle64() - t0;
```

Two metrics are reported:

- **CY** — pure cipher cycles: only the cycles the AES FSM spends computing (from `ctrl[0]=1` to `status[1]=1`).
- **CYM** — total MMIO cycles: the full software overhead including key write (4 × 32-bit writes), plaintext write (4 × 32-bit writes), control write, status polling loop, and ciphertext read (4 × 32-bit reads). Applies only to the MMIO-based accelerator implementations; ISA and pure-C implementations have no MMIO overhead.

Results are in `fw/benchmarks/resultados.txt`.
