# rocket-crypto-core

A RISC-V SoC built on top of Chipyard's Rocket Core, extended with a hardware AES-128 accelerator connected via AXI4-Lite, a custom SRAM bank at the boot address, and a UART-based bootloader for loading firmware at runtime. Developed as part of the TFG at Instituto Tecnológico de Costa Rica (CE-1114, I Semestre 2026).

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

**Prerequisites:** Ubuntu 22.04/24.04 (or WSL2), `git`, `conda` ([Miniforge](https://github.com/conda-forge/miniforge)), ~40 GB of disk and ≥ 6 GB of RAM (plus swap; the peak observed while building the simulator is 5.4 GB).

### Step 1 — Clone and install Chipyard

```bash
git clone https://github.com/jgonzaleztec/crypto-core.git
cd crypto-core
scripts/setup-chipyard.sh        # 1-3 h the first time
```

`setup-chipyard.sh` initializes the submodule and runs Chipyard's `build-setup.sh riscv-tools` (without FireSim/FireMarshal), with three workarounds needed on Ubuntu 24.04 and recent conda versions: `conda-lock` runs under Python 3.11, the official lockfile is used as is (no regeneration for glibc 2.39), and only the minimal set of Chipyard submodules is initialized (Gemmini's `ibm/rocc-software` submodule no longer exists). The script comments explain each one.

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
| `chipyard/generators/chipyard/src/main/scala/config/AES128Accelerator.scala` | Full Chisel definition of the AES-128 peripheral. Contains the AXI4 wrapper (`AES128AXI4`), the TileLink wrapper (`AES128TL`), the `CanHavePeripheryAES128` trait for SoC integration, and the `WithAES128` config fragment. |

### Hardware sources (SystemVerilog)

These files implement the AES-128 datapath in synthesizable RTL. The canonical sources are in `riscv-aes-mmio/modules/aes_128/verilog/src/`. Chipyard uses an identical copy in `chipyard/generators/chipyard/src/main/resources/vsrc/`, which the BlackBox loads with `addResource`. When you change the RTL, update both.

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
| `tests/crypto/startup.S` | Bare-metal entry point. Initializes the stack pointer, calls `main`, waits for the UART TX buffer to drain, then signals the result to Verilator via the `tohost` mechanism. |
| `tests/crypto/bootloader.c` | UART bootloader. Receives a binary payload over UART and jumps to it at `0x80010000`. See [How to run tests](#how-to-run-tests). |
| `tests/crypto/bootloader.ld` | Linker script for the bootloader. Places code at `0x80000000` (boot address). |
| `tests/crypto/payload.ld` | Linker script for UART-loaded payloads. Places code at `0x80010000`. |
| `tests/crypto/send_payload.py` | Takes a payload ELF, converts it to a raw binary with `objcopy`, and writes the bootloader protocol (sync, size, bytes) to stdout, to be piped into the simulator. |
| `tests/crypto/aes_accelerator_test.c` | Full AES-128 accelerator test: loads key + plaintext, triggers encryption, reads ciphertext, compares against NIST FIPS-197 vectors. |
| `tests/crypto/metricas/` | Performance benchmarks for four implementations (TileLink accelerator, AXI4 accelerator, custom ISA, pure C). Results in `metricas/resultados.txt`. |

### Python model

| File | Description |
|---|---|
| `riscv-aes-mmio/modules/aes_128/model/src/` | Cycle-accurate Python model of the AES register interface. Used to validate the RTL before hardware integration. |
| `riscv-aes-mmio/modules/aes_128/model/tests/` | Unit tests for the Python model (datapath and register interface). |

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
FAST=1 scripts/run-fw.sh rocket-crypto-core/tests/crypto/aes_accelerator_test.c
# ELF and UART output in build/fw/aes_accelerator_test.{elf,log}

scripts/run-tests.sh            # all 11 tests, 4 in parallel; summary in build/fw/resumen.txt
```

`FAST=1` compiles `startup.S` with `-DUART_DRAIN_ITERS=200000` instead of the default 20M-iteration UART drain delay, which brings each run down from tens of minutes to a few minutes in Verilator. The delay runs after `main` returns, so the cycle counts measured with `rdcycle` are unaffected. `run-tests.sh` uses `FAST=1` by default.

Equivalent manual commands (after `source chipyard/env.sh`):

```bash
cd rocket-crypto-core/tests/crypto
riscv64-unknown-elf-gcc -O0 -static -nostartfiles -mcmodel=medany \
  -march=rv64gc -mabi=lp64d -T bootloader.ld \
  -o aes_test.elf startup.S aes_accelerator_test.c
../../../chipyard/sims/verilator/simulator-chipyard.harness-CryptoSoCConfig \
  +permissive +max-cycles=200000000 +permissive-off aes_test.elf
```

`-mcmodel=medany` is required: the code lives at `0x80000000`, out of reach of the default `medlow` model (the link fails with `relocation truncated to fit: R_RISCV_HI20`).

The simulator runs until `startup.S` writes to the `tohost` symbol. A value of `1` means pass (the simulator exits with code 0); any other value encodes the failing test number.

**UART output** appears directly in the simulator's stdout. The `startup.S` entry point includes a busy-wait delay after `main` returns to ensure all UART bytes finish transmitting before `tohost` is written — without this delay, the simulator exits before the last bytes leave the TX FIFO. The delay is 20M loop iterations by default (`UART_DRAIN_ITERS`), which in Verilator takes tens of minutes even though the program prints its result much earlier; use `FAST=1` (see above) for simulation.

---

### Mode 2 — UART transfer (bootloader + `send_payload.py`)

In this mode, the simulator starts running the **bootloader** (burned at `0x80000000`). The bootloader waits on UART for a payload binary, copies it to `0x80010000`, then jumps to it. The payload is sent from the host using `send_payload.py`.

This mode tests the full boot flow, including UART communication, and allows you to send new payloads to a running simulator without restarting it.

**Step 1 — Build the bootloader** (linked at `0x80000000`) **and the payload** (linked at `0x80010000` with `payload.ld`):

```bash
source chipyard/env.sh
cd rocket-crypto-core/tests/crypto
CFLAGS="-O0 -static -nostartfiles -mcmodel=medany -march=rv64gc -mabi=lp64d"
riscv64-unknown-elf-gcc $CFLAGS -T bootloader.ld -o bootloader.elf startup.S bootloader.c
riscv64-unknown-elf-gcc $CFLAGS -T payload.ld    -o payload.elf    startup.S hello_payload.c
```

**Step 2 — Run the bootloader and pipe the payload into the UART:**

The simulated UART reads from the simulator's stdin. `send_payload.py` takes the payload **ELF**, converts it to a raw binary with `objcopy` (into `/tmp/payload.bin`), waits 5 s for the bootloader to start, and writes the protocol to stdout:

```bash
python3 send_payload.py payload.elf | \
  ../../../chipyard/sims/verilator/simulator-chipyard.harness-CryptoSoCConfig \
  +permissive +max-cycles=500000000 +permissive-off bootloader.elf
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

The benchmark tests in `tests/crypto/metricas/` use the `rdcycle` CSR to count clock cycles:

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

Results are in `tests/crypto/metricas/resultados.txt`.
