# crypto-core on the DE10-Standard

Two designs run the AES-128 accelerator from `hw/aes128/rtl/` (unchanged) on a
Terasic DE10-Standard (Cyclone V SX `5CSXFC6D6F31C6`) at 35 MHz. Both use the
JTAG UART on the same USB cable that programs the board:

| Design | Where | CPU that drives the AES | What it is for |
|---|---|---|---|
| Full SoC | [`rocket/`](rocket/) | Rocket RV64GC, inside Chipyard's `ChipTop` (`CryptoSoCFPGAConfig`): the AES sits on the SoC's peripheral bus at `0x1004_0000`, as in simulation | The real system: same SoC, memory map and firmware conventions as `CryptoSoCConfig`, with a smaller L2. Needs Chipyard |
| Accelerator test | this directory | Nios V/m from Platform Designer, with the AES behind an Avalon-MM bridge | A quick check of the accelerator alone: only Quartus, a ~5 min build, 13% of the device |

The rest of this file covers the accelerator test. Its flow follows the one
used in the TEC hardware-security and embedded-systems courses on the DE1-SoC:
Platform Designer generates the processor subsystem (with a PLL that turns the
50 MHz board clock into a 35 MHz system clock), and the accelerator hangs off
an exported Avalon-MM bridge. For the full SoC see
[`rocket/README.md`](rocket/README.md).

## Requirements

- Quartus Prime Lite 25.1std (or later) with Cyclone V support
- The Nios V / RiscFree component (`niosv-bsp`, `niosv-app`, `riscv32-unknown-elf` toolchain)
- `cmake` and `make`

`scripts/env.sh` finds the tools from `ALTERA_ROOT` (the install directory
that holds `quartus/`, `niosv/` and `riscfree/`), from `QSYS_ROOTDIR` (which
the Quartus installer adds to the shell profile), or from `quartus_sh` on the
`PATH`.

## Build and run

```bash
cd fpga/de10-standard
scripts/build-hw.sh --soc-only   # Platform Designer: soc_sys + .sopcinfo
scripts/build-sw.sh              # firmware (sw/aes_test) -> project/ram.hex
scripts/build-hw.sh              # Quartus map/fit/sta/asm -> project/output_files/aes_de10.sof (~5 min)
scripts/program.sh               # program the FPGA (volatile)
source scripts/env.sh && juart-terminal -c 1 -d 2 -i 0
```

After a firmware-only change, `scripts/build-sw.sh` updates the `.sof`
without a re-fit, then run `scripts/program.sh` again. The firmware prints
its report once. To see it again, press `KEY[0]` (reset) with
`juart-terminal` connected, or program the board again.

## Layout

```
fpga/de10-standard/
├── soc/build_soc.tcl      Platform Designer script: PLL (35 MHz), Nios V/m, 64 KB RAM, JTAG UART, LED PIO, Avalon bridge
├── rtl/top.sv             Top level: soc_sys + aes_avalon, power-on reset / KEY[0]
├── rtl/aes_avalon.sv      Avalon-MM agent around AES128RegisterInterface, plus a cycle counter
├── constraints/           Pins (Terasic golden top) and SDC
├── project/aes_de10.qsf   Quartus project; uses ../../../hw/aes128/rtl/*.sv directly
├── sw/aes_test/main.c     Test firmware
├── scripts/               env.sh, build-hw.sh, build-sw.sh, program.sh
└── rocket/                The full SoC (Rocket + AES) on the same board, see rocket/README.md
```

## Address map (as seen by the Nios V)

| Address | Block |
|---|---|
| `0x0000_0000` | On-chip RAM, 64 KB (code and data) |
| `0x1000_0000` | AES registers, same offsets as in `docs/ARCHITECTURE.md` (KEY0-3 `0x00`, DATA0-3 `0x10`, CTRL `0x20`, STATUS `0x24`, OUT0-3 `0x28`) |
| `0x1000_0080` | `CYCLE_LO`: 64-bit free-running cycle counter, low word. Reading it latches the high word into `CYCLE_HI` (`0x84`) |
| `0x1002_0040` | JTAG UART |
| `0x1002_0100` | LED PIO (`LEDR[9:0]`) |

The words are big-endian as in FIPS-197. Firmware that writes 32-bit
constants directly (`0x00010203` for key bytes 00 01 02 03) needs no byte swap.

## What the test does

`sw/aes_test/main.c` runs:

1. Three known-answer tests: FIPS-197 Appendix C.1, Appendix B, and all-zero key and block.
2. 1000 random key/plaintext pairs, comparing the accelerator with a software AES-128 running on the Nios V.
3. Cycle counts (system clock, 35 MHz):
   - `CY`: from the start write until the CPU sees `data_ready`.
   - `CYM`: the whole MMIO sequence (write key and data, start, poll, read the output).
   - `SW`: software AES-128 on the Nios V/m (RV32I, no multiplier).

`LEDR` shows `0x00F` while the test runs, `0x3FF` on PASS and `0x2AA` on FAIL.

## Results (2026-12-15, real board, 35 MHz)

```
=== AES-128 accelerator test, DE10-Standard (Nios V/m @ 35 MHz) ===
FIPS-197 C.1 hw=69c4e0d86a7b0430d8cdb78070b4c55a OK CY=78
FIPS-197 B   hw=3925841d02dc09fbdc118597196a0b32 OK CY=78
zero key/pt  hw=66e94bd4ef8a2c3b884cfa59ca342b2e OK CY=78
random vectors: 1000/1000 match
cycles: CY=78 CYM=943 SW=61487
RESULT: PASS
```

The accelerator is ~790x faster than software counting only the cipher
(`CY`), and ~65x faster including the MMIO cost (`CYM`). `CYM` is high because
the Nios V/m is not pipelined and each bus access takes several cycles.

### Resources (Quartus 25.1std Lite)

| Block | ALMs | Share of the device (41,910) |
|---|---|---|
| Whole design | 5,267 | 13% |
| AES accelerator (`aes_avalon`) | ~3,720 | 8.9% |
|   of which `AES128KeySchedule` | ~1,955 | 4.7% |
|   of which `AESDatapath` | ~857 | 2.0% |
| Nios V/m subsystem (`soc_sys`) | ~1,460 | 3.5% |

69 of 553 M10K blocks (64 KB RAM), 1 PLL, no DSP blocks.

### Timing: why 35 MHz

The critical path of the whole design is the AES key schedule:
`AES128KeySchedule` computes all eleven round keys combinationally from the
key, with no registers between rounds (~26.5 ns of logic, from `key_reg` to
`AES128Core|round_key`). Fmax is 35.2 MHz, so the PLL runs the system at
35 MHz:

| System clock | Worst setup slack (Slow 1100mV 85C) | Board test |
|---|---|---|
| 50 MHz (no PLL) | -7.138 ns | PASS, without timing margin |
| 35 MHz (PLL) | -0.007 ns (+0.415 ns at the 0C corner) | PASS |

At 50 MHz it still passed because that path only matters when the key changes,
and the firmware writes the key many cycles before `start`. Hardware alone
does not guarantee that gap. The proper fix is in the RTL: expand the key one
round per cycle alongside the rounds, which also shrinks the 1,955 ALMs of the
key schedule. Tracked in
[issue #13](https://github.com/jgonzaleztec/crypto-core/issues/13). Once it is
fixed, the PLL can go back to 50 MHz (`gui_output_clock_frequency0` in
`soc/build_soc.tcl`).

## Pins

From Terasic's `DE10_Standard_golden_top.qsf` (System CD v1.3.0,
`Demonstration/FPGA/golden_top/`): `CLOCK_50` `PIN_AF14`, `KEY[0]` `PIN_AJ4`,
`LEDR[0..9]` `PIN_AA24`, `AB23`, `AC23`, `AD24`, `AG25`, `AF25`, `AE24`,
`AF24`, `AB22`, `AC22`.

The JTAG chain is HPS (device 1) + FPGA (device 2). `jtagconfig` shows the
FPGA as `5CSEBA6/5CSEMA6/..` because the whole 110K-LE Cyclone V family shares
one JTAG IDCODE (`02D020DD`).
