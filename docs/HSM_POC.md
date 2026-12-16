# HSM proof of concept: architecture and specification

Status: **proposal**, December 2026. Sections marked *(baseline)* describe what
already runs on the board; everything else is design to be built and may
change as it is implemented.

## 1. Purpose

The crypto-core will serve as a proof of concept for a small hardware security
module (HSM). It acts as the root of trust for a second processor, the
*target*. In the final scenario the HSM:

1. boots itself securely;
2. reads the target's firmware over SPI or I2C;
3. verifies and decrypts it;
4. writes it back where the target boots from;
5. releases the target from reset (GPIO) only if all of the above succeeded.

This document describes the system, the boot chain, the hardware changes to
the SoC, the image formats and protocols, the security requirements, and the
work packages. It is meant for whoever implements a part of it; the secure
boot of the HSM itself (section 9, WP2) is a self-contained student project.

## 2. Baseline *(baseline)*

The SoC runs on a Terasic DE10-Standard (Cyclone V SX `5CSXFC6D6F31C6`), see
[`fpga/de10-standard/README.md`](../fpga/de10-standard/README.md):

| Item | Value |
|---|---|
| SoC | `CryptoSoCFPGAConfig`: Rocket RV64GC, L1 32 + 32 KB, L2 128 KB, 64 KB scratchpad at `0x0800_0000` |
| Clock | 35 MHz (Fmax ~37.5 MHz, limited by the AES key schedule, [#13](https://github.com/jgonzaleztec/crypto-core/issues/13)) |
| Main memory | 64 KB on-chip RAM at `0x8000_0000` (board RTL, preloaded with the firmware) |
| Crypto | AES-128 accelerator at `0x1004_0000` (**encryption only**, ~80-90 cycles per block); `xcry.*` instructions for AES rounds, SHA-256 helpers, CRC32 and CLMUL ([`ARCHITECTURE.md`](ARCHITECTURE.md)) |
| I/O | SiFive UART at `0x1002_0000`, bridged to the JTAG UART (read with `juart-terminal` over the programming cable) |
| Boot | Chipyard's boot ROM at `0x1_0000`; the `custom_boot` pin makes it jump to `0x8000_0000` |
| Usage | 88% of the ALMs, 73% of the M10K blocks |

Two consequences shape the design:

- **Logic is the scarce resource**, not memory. New peripherals must be small.
- **The AES accelerator only encrypts.** Decryption must use a mode that needs
  only the forward cipher: CTR (or GCM, which is CTR plus GHASH; `xcry.clmul`
  helps with GHASH).

## 3. System context

```
          ┌──────────────────────── HSM (crypto-core, DE10-Standard) ───────────────────────┐
 host PC  │  JTAG UART ── UART ── Rocket ── AES / SHA-256                                     │
 (debug,  │                         │                                                        │
  loading)│                         ├── emulated flash (BL1 image)                           │
          │                         ├── SPI / I2C controller ─────────────┐                  │
          │                         └── GPIO ── target reset ─────────┐   │                  │
          └───────────────────────────────────────────────────────────┼───┼──────────────────┘
                                                                      │   │
          ┌──────────────────────────── target ───────────────────────▼───▼──────────────────┐
          │  CPU held in reset ── its boot memory (encrypted firmware, then plaintext)       │
          └──────────────────────────────────────────────────────────────────────────────────┘
```

The target is first a Nios V/m on the **same FPGA** (the `aes-niosv` design
already builds one), wired to the Rocket's SPI/I2C and GPIO inside the
device. That allows the whole flow to be tested on one board. A second board
can replace it later by moving the same signals to GPIO pins.

## 4. Boot chain

| Stage | Where it lives | Mutable? | Job |
|---|---|---|---|
| **BL0** | Boot ROM inside the SoC (`0x1_0000`) | No: fixed when the SoC is generated. Root of trust | Copy BL1 from the emulated flash into the scratchpad; in WP2, verify it (and later decrypt it) before jumping |
| **BL1** | Emulated external flash (`0x6000_0000`) | Yes, by rebuilding the flash image (no SoC regeneration) | Small loader: receive the application over UART into the scratchpad, check it, jump |
| **Application** | Loaded over UART into the scratchpad | Yes, at every run | Tests, and in the final scenario the target provisioning (section 7) |

Loading the application over UART instead of storing it keeps the on-chip
memory small and makes debugging fast: a new application needs no FPGA build.
In phase 1 BL1 is stored in plaintext; WP2 adds its verification and, later,
encryption.

Control flow at reset:

1. The core starts at the boot ROM (`custom_boot` tied to 0 from now on).
2. BL0 copies BL1 to the top of the scratchpad, runs `fence.i` and jumps.
3. BL1 sets the UART divisor, announces itself, receives the application at
   the bottom of the scratchpad, checks it, runs `fence.i` and jumps.

`fence.i` is required before jumping to anything written through the data
cache: Rocket's instruction and data caches are not coherent with each other.

## 5. Hardware changes to the SoC

All changes go into `CryptoSoCFPGAConfig` and the board RTL;
`CryptoSoCConfig` (simulation and CI) stays as it is.

### 5.1 Memory: scratchpad only

The external memory port and the board RAM go away. A single on-chip
scratchpad takes the main-memory address, so linker scripts, the boot
address and the existing firmware conventions keep working:

```scala
new testchipip.soc.WithMbusScratchpad(base = 0x80000000L, size = 128 * 1024) ++
new testchipip.soc.WithNoScratchpads ++              // drop AbstractConfig's 64 KB one at 0x0800_0000
new freechips.rocketchip.subsystem.WithNoMemPort ++  // no axi4_mem port, no axi4_ram
```

- `WithNoScratchpads` is needed because `WithScratchpad` appends to the list.
- 128 KB costs about the same block RAM as today's 64 KB scratchpad plus
  64 KB RAM. 256 KB also fits but leaves the M10K blocks at ~88%. The size is
  probably limited to powers of two.
- The scratchpad sits behind the L2, so it is cacheable like the current RAM.
- To verify: the L2 with no memory port, only the scratchpad behind it.

Layout of the 128 KB scratchpad:

| Range | Use |
|---|---|
| `0x8000_0000` - `0x8001_CFFF` | Application (~116 KB), linked with `fw/common/bootloader.ld` |
| `0x8001_D000` - `0x8001_EFFF` | BL1 code and data (8 KB), copied by BL0 |
| `0x8001_F000` - `0x8001_FFFF` | Stack (4 KB), shared by BL0 and BL1 |

### 5.2 Boot ROM with BL0

`WithBootROM` hard-codes Chipyard's image (`contentFileName`), so BL0 needs a
small config fragment that sets `BootROMLocated(...).contentFileName` to its
own image, built from a `bootrom.S` in the fork. BL0 runs from ROM: no
writable `.data`/`.bss` in the image, stack in the scratchpad. Changing BL0
means regenerating the SoC and a full Quartus build, so it should be small
and change rarely.

### 5.3 Emulated flash

A read-only AXI4 memory in the board RTL, on the existing MMIO port at
`0x6000_0000` (it replaces `axi4_err`). Size 8-16 KB, initialized from a
`.mif` like `axi4_ram` today, so a new BL1 image only needs
`quartus_cdb --update_mif` and `quartus_asm`. Being outside `ChipTop`, it
models an external chip: everything in it is untrusted until BL0 verifies it.

Later (WP5), it can become a real SPI flash interface: Chipyard's
`WithSPIFlash` adds SiFive's SPI flash controller with a memory-mapped read
window (`0x2000_0000`), and the board RTL provides an SPI flash model behind
its pins. The software view stays "read memory", but the bytes cross a real
SPI bus that can be probed or tampered with.

### 5.4 Peripherals for the target

| Fragment | Address | Use |
|---|---|---|
| `WithGPIO(width = 4)` | `0x1001_0000` (default) | Target reset (and spare lines) |
| `WithSPI` | `0x1003_1000` (default) | Link to the target's boot memory |
| `WithI2C(address = 0x1005_0000)` | **not** the default | Alternative link. The default address (`0x1004_0000`) collides with the AES accelerator |

All are SiFive register blocks driven by polling. They need no block RAM, but
the logic must be measured against the 12% of ALMs left.

The target's reset line must be **asserted by default**: held by the board
RTL (or a pull resistor on a real board) while the HSM itself is in reset, so
the target cannot start before the HSM has decided.

### 5.5 Proposed memory map

| Address | Size | Block | Status |
|---|---|---|---|
| `0x0001_0000` | 64 KB | Boot ROM (BL0) | Change: BL0 image |
| `0x1001_0000` | 4 KB | GPIO | New |
| `0x1002_0000` | 4 KB | UART | Baseline |
| `0x1003_1000` | 4 KB | SPI | New |
| `0x1004_0000` | 4 KB | AES-128 accelerator | Baseline |
| `0x1005_0000` | 4 KB | I2C (optional) | New |
| `0x6000_0000` | 8-16 KB | Emulated flash (BL1 image), read-only | New (board RTL) |
| `0x8000_0000` | 128 KB | Scratchpad (main memory) | Change: replaces the board RAM |

## 6. Images and protocols

All multi-byte fields are little-endian. Hash values are SHA-256.

### 6.1 BL1 image (emulated flash)

| Offset | Size | Field |
|---|---|---|
| 0 | 4 | Magic `"BL1\0"` |
| 4 | 4 | Format version |
| 8 | 4 | Firmware version (for rollback protection, WP5) |
| 12 | 4 | Payload size in bytes |
| 16 | 4 | Flags: bit 0 = encrypted (WP2+) |
| 20 | 12 | Reserved (zero); nonce when encrypted |
| 32 | 32 | SHA-256 of the payload as stored |
| 64 | 64 | Authentication tag or signature (WP2), zero in phase 1 |
| 128 | size | Payload (BL1 code, linked at its scratchpad address) |

Phase 1 checks only the magic, the size and the hash. WP2 decides the
authentication scheme (section 8.2) and fills the tag field.

### 6.2 Application over UART

The JTAG path drops bytes: `jtagd` may merge fast writes into one JTAG scan
and silently discard some of them. This was found in the hardware-security
course, whose host tool waits for an echo of each byte before sending the
next. On the HSM board, the bridge between the JTAG UART and the SoC UART
loses nothing; the losses are all on the host side. The loader therefore
works in acknowledged frames:

```
host -> BL1   'L' size(4) crc32(4)                    start, total size and CRC of the whole image
BL1  -> host  'A' | 'N'                               accept, or refuse (too large)
host -> BL1   seq(2) len(1) data(len) crc32(4)        one frame, len <= 64
BL1  -> host  'A' seq(2) | 'N' seq(2)                 ack, or resend this frame
...
BL1  -> host  'D' | 'E'                               whole-image CRC matched (then jump), or error
```

The host resends a frame after a timeout or a `'N'`. Frames make the transfer
fast (a 100 KB image in seconds, against minutes with a per-byte echo).

Host side: `fpga/de10-standard/host/load.py IMAGE.elf`. It runs
`juart-terminal --quiet --no-quit-on-ctrl-d` as a subprocess (the flag lets
any byte value through), converts the ELF with `objcopy`, sends the frames,
then stays attached and prints the application's output. The JTAG clock must
be 6 MHz (`scripts/env.sh` sets it).

### 6.3 Target firmware image

The image the HSM reads from the target's boot memory. It is processed in
chunks, so its size does not depend on the scratchpad:

| Part | Content |
|---|---|
| Header | Magic, format version, firmware version, chunk size (e.g. 4 KB), chunk count, nonce |
| Chunk table | SHA-256 of each encrypted chunk |
| Header tag | MAC or signature over the header and the chunk table |
| Chunks | Firmware encrypted with AES-128-CTR, the counter derived from the nonce and the chunk index |

Processing:

1. Read and authenticate the header and chunk table. Stop on failure.
2. For each chunk:
   1. Read it into one scratchpad buffer.
   2. Hash it and compare against the table.
   3. Decrypt it in place.
   4. Write it to the destination.

   Each chunk is read once and checked before use. A second read of the
   source could return different data than the first.
3. After the last chunk, release the target's reset.
4. On any failure, keep the reset asserted, erase what was written, and
   report.

Where the plaintext goes is an open decision (section 10). Writing it back to
the target's own flash leaves the firmware readable by anyone with a probe.

## 7. Application: target provisioning

The final application implements section 6.3 over the chosen link:

- **Link driver:** SPI (or I2C) transactions to the target's boot memory.
- **Image processing:** chunked authentication and decryption, using the AES
  accelerator in CTR mode and SHA-256 with the `xcry.*` helpers.
- **Reset control:** a GPIO line, asserted by default.
- **Report:** UART messages to the host (success, failing chunk, reason).

Before that, the application slot is used for tests: accelerator and
instruction tests already in `fw/`, link tests, and timing measurements.

## 8. Security

### 8.1 Assets and attacker

| Asset | Why it matters |
|---|---|
| HSM keys (BL1 authentication, firmware decryption) | Everything else depends on them |
| BL1 and the application | They hold the keys in use and decide what the target runs |
| Target firmware | Confidentiality (encrypted at rest) and integrity |

The attacker can read and rewrite anything outside the SoC: the emulated
flash, the target's memory, the SPI/I2C bus and the UART. They cannot
change the SoC's logic or the boot ROM. Side-channel and fault attacks on the
HSM are out of scope for the proof of concept, but they are a natural
follow-up for the hardware-security course: the AES accelerator has no
countermeasures.

### 8.2 Requirements

| # | Requirement | Phase |
|---|---|---|
| S1 | Nothing runs or is released before it is verified: BL0 checks BL1, BL1 checks the application, the application checks each target chunk | 1 (integrity), WP2 (authenticity) |
| S2 | Verify and use the same bytes: one read of each image or chunk into the scratchpad | 1 |
| S3 | `fence.i` before jumping to code written through the data cache | 1 |
| S4 | The target stays in reset unless provisioning succeeds, including during the HSM's own reset | WP3 |
| S5 | On failure, erase partial results (scratchpad, target memory) and stop | WP3-WP4 |
| S6 | Firmware versions never go backwards (monotonic counter) | WP5 |
| S7 | Keys live in a key store readable only by BL0, lockable after boot (emulated OTP) | WP5 |
| S8 | No debug access in the final build (`WithNoDebug`, JTAG debug already tied off today) | WP5 |

For WP2 the authentication can start symmetric, which is cheap to compute: an
HMAC-SHA-256 or AES-CMAC over the image with a key in BL0 or the key store.
An asymmetric signature (ECDSA or Ed25519) removes the key from the device,
but costs much more software time on a 35 MHz core; measure it before
deciding.

## 9. Work packages

| WP | Content | Deliverables | Done when |
|---|---|---|---|
| WP0 *(done)* | SoC on the board | `fpga/de10-standard/` | AES tests pass on the Rocket |
| WP1 | Scratchpad-only memory, BL0 copy loop, plaintext BL1 in emulated flash, UART loader and `load.py` | Config fragment, board RTL, `bootrom.S`, BL1, host tool, README | Any test from `fw/` loads over the JTAG UART and runs, repeatedly, without an FPGA build |
| WP2 | **Secure boot of BL1** (student project) | BL0 verification (hash, then MAC or signature), image tool that builds and signs BL1 images, then AES-CTR encryption of BL1 | A valid BL1 boots; a modified image, a wrong tag, a wrong size or a truncated image are each rejected with a clear message; boot time is measured |
| WP3 | Target link | GPIO, SPI (or I2C) in the config; Nios V target on the same FPGA with its reset driven by the HSM | The HSM reads and writes the target's boot memory and releases it; the target prints from its firmware |
| WP4 | Target provisioning | Image tool for target images, provisioning application | Valid images provision and boot the target; any modified chunk or header stops the process with the target still in reset |
| WP5 | Hardening | Rollback counter, emulated OTP key store, `WithNoDebug`, SPI flash emulation | Each requirement S6-S8 has a test |

WP2 only needs WP1. Until WP1 exists, the student can start in simulation:
BL0's verification code runs as an ordinary firmware test on the current SoC
(`fw/tests/`, `scripts/run-fw.sh`) with the BL1 image linked in as data.

## 10. Open decisions

- **Where the target's plaintext goes:** its RAM (through a load or debug
  interface), its flash (simple, but the firmware is then stored in clear),
  or the HSM serving as the target's flash and decrypting on each read
  (strongest, most work).
- **SPI or I2C** for the target link, and which target CPU on a second board.
- **Authentication scheme** for BL1 and target images (section 8.2).
- **Key provisioning:** how keys get into the emulated OTP, and how the image
  tools get them.
- **Scratchpad size:** 128 KB unless an application needs more.

## 11. References in this repository

- [`fpga/de10-standard/README.md`](../fpga/de10-standard/README.md): board flow, resources, timing
- [`docs/ARCHITECTURE.md`](ARCHITECTURE.md): register maps, `xcry.*` instructions
- `fw/bootloader/`: the simulation UART bootloader (no acknowledgements; it stays as it is for CI)
- `fw/ci/`: functional tests of the AES and SHA-256 paths
- `chipyard/generators/chipyard/src/main/scala/config/fragments/PeripheralFragments.scala`: `WithBootROM`, `WithGPIO`, `WithSPI`, `WithSPIFlash`, `WithI2C`, `WithNoDebug`
