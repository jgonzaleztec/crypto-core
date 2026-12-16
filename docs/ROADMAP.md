# Roadmap

Where the crypto-core is going and how the work is ordered. This document
records the two uses the SoC is meant for, the proposal for selecting
its features per use case, and the next steps. The HSM details are in
[`HSM_POC.md`](HSM_POC.md).

## 1. Two use cases, one SoC

The same SoC (Rocket core, AES-128 accelerator, `xcry.*` instructions) is
meant to serve two different uses:

| | Microcontroller for teaching | HSM proof of concept |
|---|---|---|
| Who uses it | Students in the courses | One student project (secure boot), then the HSM work |
| What they do | Write, build and load their own programs over the UART loader, bare-metal or on an RTOS (Zephyr); use the board's peripherals (LEDs, switches, buttons, 7-segment displays, ADC, headers) | Boot a signed and encrypted BL1, then verify, decrypt and provision a second CPU's firmware |
| Core | With FPU (students use `float`; Zephyr can use it) | Without FPU (area, smaller attack surface) |
| Memory | As much as fits (Zephyr with drivers and a shell needs 50-100 KB) | 128 KB scratchpad |
| Peripherals | GPIO, SPI, I2C, PWM, timer interrupts | Target link (GPIO, SPI or I2C) |
| Debug | Useful: RISC-V JTAG debug with GDB | Disabled (requirement S8 in `HSM_POC.md`) |
| Boot | BL0 -> BL1 (loader) -> program, no verification | BL0 verifies and decrypts BL1 |

Much of the work is shared by both: the boot chain (BL0 in the boot ROM,
BL1 in an emulated flash), the fixed memory layout (loader in the first 4 KB,
programs from `0x8000_1000`), the UART loader and `host/load.py`, and the
software tree, which already takes its `-march` from the generated SoC
(`fpga/de10-standard/scripts/build-payload.sh` reads `riscv,isa` from the
device tree).

Peripherals come from Chipyard (sifive-blocks), not from custom board RTL:
Zephyr already has drivers for them (`sifive,uart0`, `sifive,gpio0`,
`sifive,spi0`, `sifive,pwm0`, and `opencores,i2c` for Chipyard's I2C), the
same blocks as on the HiFive1 boards.

## 2. Features selected by profiles (proposal)

Today each SoC variant is a Scala class in the Chipyard fork
(`CryptoSoCConfig`, `CryptoSoCFPGAConfig`), and the FPGA port is written for
one of them. Instead, a **profile** file describes a use case, and every
flow (simulation, FPGA, software) builds whatever the profile selects:

```toml
# soc/profiles/mcu.toml
description = "Microcontroller for teaching"

[core]
fpu = true

[memory]
main = "scratchpad"     # "scratchpad" (on-chip, at 0x8000_0000) or "dram" (memory port)
size_kb = 128           # 64, 128 or 256
l2_kb = 0               # 0 (no L2), 128 or 512

[accelerators]
aes = "axi4"            # "axi4", "tilelink" or "none"

[peripherals]
gpio = true
spi = true
i2c = true
pwm = true

[debug]
jtag = true

[clock]
mhz = 35                # what the device tree reports (UART, timer)
```

Two profiles ship ready to use, `mcu` and `hsm`, plus `thesis` (today's
`CryptoSoCConfig`, used by CI and by the reference cycle counts). A new use
case is a new file.

**How a profile becomes a SoC.** Chipyard composes a configuration from the
command line: `CONFIG=FragA_FragB_Base` stacks those classes (left to right,
decreasing precedence). So:

- The Chipyard fork gets a library of small fragments without arguments,
  one per option value (`WithCryptoNoFPU`, `WithCryptoScratchpad128K`,
  `WithCryptoNoL2`, `WithCryptoAESNone`, `WithCryptoGPIO`, ...), on top of a
  common base. Option values are therefore a fixed list (sizes 64/128/256,
  and so on), which keeps every combination reproducible.
- A small resolver in this repo (`soc/profile.py`) reads a profile, checks
  it (for example, a scratchpad-only SoC needs the BL0 boot path; `aes =
  "none"` removes the AES tests from the software set), and prints the
  `CONFIG` string. Chipyard names its output directory after `CONFIG`, so
  each profile gets its own generated sources.
- Simulation (`scripts/build-sim.sh PROFILE=mcu`), the FPGA port
  (`gen-rtl.sh PROFILE=mcu`) and the software (`-march`, peripherals,
  memory size from the generated device tree) all take the profile.

**Independent of the FPGA port.** Profiles and the resolver live at the top
of the repository (a new `soc/` directory), not under `fpga/`. A board port
takes whatever SoC a profile generated: its top level adapts to the ports
that `ChipTop` has (memory port or not, GPIO pins or not), driven by
defines that `gen-rtl.sh` derives from the profile, and Quartus decides if it
fits. Another board would be another directory under `fpga/` that reuses the
same profiles.

Limits of the proposal:

- The `xcry.*` instructions are built into the rocket-chip fork's ALU and
  are not optional; making them a profile option needs a rocket-chip change.
- Each profile is a full Chipyard build (about 10 minutes to generate RTL,
  more for a simulator) and its own generated directory on disk. CI keeps
  building one profile (`thesis`) in full; other profiles can be checked by
  elaboration only.
- Not every combination is meaningful. The resolver rejects the known bad
  ones; the board build is the final check.

## 3. Order of work

| Step | Content | For |
|---|---|---|
| 1. Profiles | `soc/` with the resolver and the `thesis`, `mcu` and `hsm` profiles; fragment library in the Chipyard fork; `build-sim.sh` and `gen-rtl.sh` take `PROFILE`; the board top adapts to the generated ports | Both |
| 2. Common base (WP1b in `HSM_POC.md`) | Scratchpad-only memory, BL0 in the boot ROM, emulated flash holding the loader as BL1; tested in simulation first, then on the board | Both |
| 3. Microcontroller peripherals | GPIO to LEDs, switches, buttons and 7-segment displays; SPI (the board's ADC), I2C, PWM; correct clock frequencies in the device tree | Microcontroller (GPIO also serves the HSM target link) |
| 4. Zephyr | A Zephyr board for the SoC (devicetree, Kconfig, defconfig), hello world and blinky loaded with `host/load.py` | Microcontroller |
| 5. HSM | WP2 (secure boot, student) can start in parallel with steps 2-4; then WP3-WP5 of `HSM_POC.md` | HSM |
| Later | RISC-V JTAG debug with GDB on the microcontroller; registered AES key schedule ([#13](https://github.com/jgonzaleztec/crypto-core/issues/13)) if the clock must go up | Both |

## 4. Open decisions

- **L2 in the `hsm` profile.** With a scratchpad as main memory, the L2
  caches on-chip memory as fast as itself; dropping it frees about 6,350 ALMs
  and 142 M10K blocks. The `mcu` profile drops it to make room for the FPU and
  the peripherals.
- **Naming.** The SoC is no longer only a crypto SoC (the `mcu` profile may
  leave the AES out). The Chipyard classes (`CryptoSoC*`) and possibly the
  repository could get a more general name.
- **Profile format.** TOML (comments, readable, `tomllib` in Python's
  standard library) is the proposal.
- **Memory size of the `mcu` profile.** 128 KB, or 256 KB if the block RAM
  allows it once the L2 is gone.
