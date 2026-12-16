# crypto-core on the DE10-Standard

Runs the full Chipyard SoC (Rocket RV64GC core, L2, AES-128 accelerator,
`xcry.*` instructions) on a Terasic DE10-Standard (Cyclone V SX
`5CSXFC6D6F31C6`) at 35 MHz. The SoC is `CryptoSoCFPGAConfig`, which is
`CryptoSoCConfig` with the L2 cut from 512 KB to 128 KB so that it fits in the
device's block RAM. Everything else is the same: core, L1 caches, scratchpad,
AES accelerator and memory map.

Chipyard generates `ChipTop` and the FPGA top level (`rtl/top_rocket.sv`)
uses it unchanged, in place of the simulation harness. Everything the harness
models (memory, clock, UART, boot) is provided by small RTL blocks and a
Platform Designer subsystem. Firmware output goes through the JTAG UART on
the same USB cable used to program the board.

[`aes-niosv/`](aes-niosv/) holds a separate, much smaller design that tests
the AES accelerator alone under a Nios V/m (Quartus only, no Chipyard, a
~5 minute build). It is useful to check the accelerator RTL quickly; the
crypto-core is the SoC described here.

## Requirements

- Chipyard installed with `scripts/setup-chipyard.sh` (it generates the RTL and
  provides the `riscv64-unknown-elf` toolchain)
- Quartus Prime Lite 25.1std (or later) with Cyclone V support, found through
  `ALTERA_ROOT`, `QSYS_ROOTDIR` or `quartus_sh` on the `PATH` (see
  `scripts/env.sh`)
- About 4 GB of free RAM for Quartus (peak 3.2 GB in the fitter)

## Build and run

```bash
cd fpga/de10-standard
scripts/gen-rtl.sh      # Chipyard -> gen/ (ChipTop Verilog + gen/files.qsf), ~10 min
scripts/build-sw.sh     # firmware (sw/aes_rocket_test.c) -> project/rocket_ram.{mif,hex}
scripts/build-hw.sh     # aux_sys (Platform Designer) + Quartus -> project/output_files/rocket_de10.sof, ~20 min
scripts/program.sh      # program the FPGA (volatile)
```

Then open the terminal and press `KEY[0]` (reset) to run the test from the
start:

```bash
source scripts/env.sh
juart-terminal -c 1 -d 2 -i 0      # Ctrl-C to quit
```

Expected output:

```
=== AES-128 accelerator test, CryptoSoCConfig on DE10-Standard (Rocket @ 35 MHz) ===
FIPS-197 C.1 hw=69c4e0d86a7b0430d8cdb78070b4c55a OK CY=78
FIPS-197 B   hw=3925841d02dc09fbdc118597196a0b32 OK CY=86
zero key/pt  hw=66e94bd4ef8a2c3b884cfa59ca342b2e OK CY=86
random vectors: 1000/1000 match
cycles: CY=89 CYM=284 SW=7136
RESULT: PASS
```

`LEDR[0]` blinks at about 2 Hz while the 35 MHz clock runs.

Notes on the terminal:

- Only one `juart-terminal` can be connected at a time.
- The firmware prints its report once. Output written while no terminal is
  connected waits in the JTAG UART buffer (1 KB) and goes to the first
  reader. Connect first, then press `KEY[0]`.
- `KEY[0]` resets the SoC but not the RAM: the firmware image is loaded only
  when the FPGA is programmed. A program that changes its global variables
  starts the next run with the values the previous one left. Run
  `scripts/program.sh` again for a clean image.

### Changing only the firmware

`scripts/build-sw.sh [program.c]` builds the program. If the Quartus project
has already been compiled (`project/db/` exists), it also writes the new image
into the `.sof` with `quartus_cdb --update_mif` and `quartus_asm`, without a
re-fit (about a minute). Then run `scripts/program.sh`.

Programs link with `fw/common/bootloader.ld` and `fw/common/startup.S`, as in
simulation. They must set the UART divisor themselves (see the next section).
`build-sw.sh` rejects a program whose stack (`_stack_top`, 32 KB above the
image) would end past the 64 KB RAM: the RAM ignores the upper address bits,
so the stack would wrap onto the program.

`program.sh` refuses to program a `.sof` older than the firmware image
(`project/rocket_ram.mif`), which is what an interrupted `build-sw.sh` leaves;
`FORCE=1 scripts/program.sh` overrides the check.

### More than one board

The scripts use JTAG cable 1 and device 2 (the FPGA; the HPS is device 1), and
set the JTAG clock to 6 MHz on that cable only. With several boards connected,
pick one with `jtagconfig` and export `JTAG_CABLE` (and `JTAG_DEVICE` if
needed) before running `program.sh` and `juart-terminal -c $JTAG_CABLE -d
$JTAG_DEVICE -i 0`.

### Testbenches

`tb/run.sh` runs the Icarus Verilog testbenches of the board RTL:
`axi4_ram` (preload, bursts, byte strobes, backpressure, IDs) and
`uart_jtag_bridge` (both directions, including host input while the host is
not reading the output).

## How the board replaces the simulation harness

```
                 CLOCK_50                       USB-Blaster (JTAG)
                    │                                   │
             ┌──────▼──────────── aux_sys ──────────────▼──────┐
             │  PLL 50 -> 35 MHz              JTAG UART (Avalon) │
             └──────┬─────────────────────────────────▲─────────┘
               sys_clk                                 │
    ┌───────────────▼──────────── ChipTop ───────┐    │
    │ Rocket RV64GC, L1 32+32 KB, L2 128 KB      │  uart_jtag_bridge
    │ scratchpad 64 KB, AES-128, UART            │    │
    │                                  uart tx/rx├────┘  (also on GPIO[1:0])
    │  axi4_mem (0x8000_0000)   axi4_mmio (0x6000_0000)
    └──────┬──────────────────────────┬──────────┘
       axi4_ram (64 KB)            axi4_err (DECERR)
```

| Block | File | Replaces / does |
|---|---|---|
| `aux_sys` | `soc/build_aux.tcl` | Platform Designer: PLL (50 -> 35 MHz) and a JTAG UART with its Avalon agent exported |
| `axi4_ram` | `rtl/axi4_ram.sv` | Main memory at `0x8000_0000` (the harness's `SimAXIMem`/`AXI4RAMBankModel`): 64 KB of M10K, preloaded with the firmware |
| `axi4_err` | `rtl/axi4_err.sv` | DECERR responder on the unused MMIO port |
| `uart_jtag_bridge` | `rtl/uart_jtag_bridge.sv` | Connects the SoC's UART (115200 8N1) to the JTAG UART in both directions |
| `EICG_wrapper` | `rtl/EICG_wrapper.v` | Chipyard's clock gate is a latch; on the FPGA the clock passes through ungated |
| Reset | `rtl/top_rocket.sv` | Power-on counter and `KEY[0]`, synchronized to `sys_clk` and held until the PLL locks |
| Boot | `rtl/top_rocket.sv` | `custom_boot = 1`: on reset the SoC writes `0x8000_0000` to its boot address register and raises MSIP, so the boot ROM jumps straight to the firmware |

JTAG debug and serial-TL are tied off. The SoC's UART is also on
`GPIO[1]` (TX, `PIN_AK2`) and `GPIO[0]` (RX, `PIN_W15`, pull-up) for a 3.3 V
USB-serial adapter. RX from the JTAG bridge and from the pin are ANDed, so
either one works while the other idles.

LEDs: `LEDR[0]` heartbeat, `LEDR[1]` SoC in reset, `LEDR[2]` UART activity,
`LEDR[3]` PLL locked.

### UART divisor

The SiFive UART comes out of reset with `div = 0x10F4`, the value for 500 MHz.
At 35 MHz and 115200 baud the firmware must write the divisor (`0x1002_0018`)
before printing; `sw/aes_rocket_test.c` writes `35000000 / 115200 - 1 = 302`
(303 cycles per bit). `uart_jtag_bridge` uses `CLKS_PER_BIT = 304`; the 0.3%
difference is well inside UART tolerance.

## Results (2026-12-15, real board, 35 MHz)

The test (`sw/aes_rocket_test.c`) is the same one the Nios V example runs
(`aes-niosv/sw/aes_test/main.c`): three FIPS-197 known-answer tests, 1000 random
vectors against a software AES-128 running on the Rocket, and cycle counts
read with `rdcycle`:

| Measure | Rocket (this port) | Nios V/m (`aes-niosv/`) |
|---|---|---|
| `CY`: start until the CPU sees `data_ready` | 78-89 | 78 |
| `CYM`: whole MMIO sequence (key, data, start, poll, read) | 284 | 943 |
| `SW`: software AES-128 | 7,136 | 61,487 |

The accelerator itself takes the same time in both. Software AES on the
64-bit core with caches is 8.6x faster than on the Nios V/m (RV32I, no
multiplier), so the accelerator's advantage drops to about 25x counting MMIO.

### Resources (Quartus 25.1std Lite)

| Resource | Used | Device |
|---|---|---|
| ALMs | 36,798 (88%) | 41,910 |
| Registers | 37,837 | |
| M10K blocks | 403 (73%), 2.69 Mbit | 553 |
| DSP blocks | 14 | 112 |
| PLLs | 1 | 15 |

By block (synthesis, ALUTs): Rocket tile with FPU ~31.8 k, L2 ~9.1 k, AES
~4.6 k, buses and peripherals ~5 k. Block RAM: L1 caches 0.55 Mbit, L2
1.09 Mbit, scratchpad and `axi4_ram` 0.52 Mbit each.

Logic is the tight resource, not memory. The unmodified `CryptoSoCConfig`
does not fit: its 512 KB L2 alone needs 4.3 Mbit, about 512 M10K blocks.

### Timing

Worst setup slack at 35 MHz is +1.894 ns (Slow 1100mV 85C), Fmax 37.5 MHz;
hold, recovery and removal all pass. As in the Nios V example, the critical
path is the AES key schedule (`key_reg` -> `AES128Core|round_key`), not the
Rocket core. See [issue #13](https://github.com/jgonzaleztec/crypto-core/issues/13).

Build times on an 8-core laptop: `gen-rtl.sh` ~10 min, Quartus ~20 min
(map 5, fit 14, sta and asm 1).

## Gotchas found during the port

- **Block RAM inference.** Quartus 25.1 builds `axi4_ram` out of flip-flops,
  without any warning, if the byte enables are written as a `for` loop. With
  256 KB that meant 2.1 M registers, 23 GB of memory and 2.5 hours of
  synthesis before the fit failed. The byte enables are written out one by one.
- **`update_mif` ignores `$readmemh`.** For a RAM initialized with
  `$readmemh`, `quartus_cdb --update_mif` silently reuses the copy it made in
  `db/` during synthesis. The firmware would never change. `axi4_ram` uses the
  `ram_init_file` attribute with a `.mif` in synthesis, and `$readmemh` only
  in simulation.
- **`EICG_wrapper` is listed twice.** `top.f` includes Chipyard's copy;
  `gen-rtl.sh` drops it in favor of `rtl/EICG_wrapper.v`.
- **The UART bootloader does not fit yet.** `fw/bootloader/` loads payloads at
  `0x8001_0000`, exactly 64 KB in, which aliases onto the bootloader itself
  with a 64 KB RAM. It needs a 128 KB `axi4_ram` (`ADDR_BITS = 17` in
  `rtl/top_rocket.sv`, plus `WORDS` in `scripts/build-sw.sh`).

## Layout

```
fpga/de10-standard/
├── rtl/top_rocket.sv          Top level: ChipTop + aux_sys + memory, reset, boot, LEDs
├── rtl/axi4_ram.sv            AXI4 main memory (M10K, .mif in synthesis, .hex in simulation)
├── rtl/axi4_err.sv            DECERR responder for the MMIO port
├── rtl/uart_jtag_bridge.sv    SoC UART <-> JTAG UART
├── rtl/EICG_wrapper.v         Ungated clock "gate" for the FPGA
├── soc/build_aux.tcl          Platform Designer script for aux_sys (PLL + JTAG UART)
├── tb/                        Icarus testbenches for axi4_ram and uart_jtag_bridge (tb/run.sh)
├── constraints/               Pins and SDC
├── project/rocket_de10.qsf    Quartus project; sources ../gen/files.qsf
├── sw/aes_rocket_test.c       Test firmware
├── scripts/                   env.sh (Quartus environment, shared), gen-rtl.sh, build-sw.sh, build-hw.sh, program.sh
├── gen/                       Generated by gen-rtl.sh (gitignored)
└── aes-niosv/                 Standalone accelerator test with a Nios V/m (own README and scripts)
```

Nothing generated is committed: `gen/`, the Platform Designer output, the
Quartus databases and reports, the firmware images and the `.sof` are all
rebuilt by the scripts.
