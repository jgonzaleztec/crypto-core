# System Architecture

This document describes the hardware architecture of the `rocket-crypto-core` SoC as it stands at the end of the TFG. It covers the top-level structure, the memory map, the bus hierarchy, and the AES-128 accelerator design in detail.

---

## Table of contents

- [SoC overview](#soc-overview)
- [Memory map](#memory-map)
- [Bus hierarchy](#bus-hierarchy)
- [AES-128 accelerator](#aes-128-accelerator)
- [Custom ISA extensions](#custom-isa-extensions)
- [Firmware infrastructure](#firmware-infrastructure)

---

## SoC overview

The SoC is defined by the `CryptoSoCConfig` Chipyard configuration class:

```scala
class CryptoSoCConfig extends Config(
  new WithAES128(useAXI4=true, useBlackBox=true) ++
  new freechips.rocketchip.subsystem.WithDefaultMMIOPort ++
  new freechips.rocketchip.rocket.WithNHugeCores(1) ++
  new chipyard.config.AbstractConfig)
```

The key components are:

| Component | Description |
|---|---|
| **Rocket Core** | 64-bit in-order RISC-V processor (RV64GC ISA + custom crypto extensions). Single core, `WithNHugeCores(1)` selects the larger pipeline variant. |
| **AXI4 SRAM** | 256 KiB SRAM bank (`AXI4RAMBankModel`) at `0x80000000`. This is the boot address. All firmware runs from here. |
| **AES-128 accelerator** | Custom MMIO peripheral at `0x10040000`. AXI4-Lite register interface, 3-state FSM, SystemVerilog blackbox. |
| **UART** | SiFive UART at `0x10020000`. Used for debug output and for the UART bootloader. |
| **Peripheral bus (PBUS)** | TileLink bus connecting the core to all peripherals. |
| **MMIO port** | `WithDefaultMMIOPort` exposes a default AXI4 MMIO port for off-chip or simulated peripherals. |

```
┌─────────────────────────────────────────────────────────────┐
│                        CryptoSoCConfig                      │
│                                                             │
│   ┌──────────────┐    ┌──────────────────────────────────┐  │
│   │  Rocket Core │    │      Memory subsystem             │  │
│   │  RV64GC +    │    │  AXI4RAMBankModel @ 0x80000000   │  │
│   │  xcry.*      │    │  256 KiB SRAM (boot address)     │  │
│   └──────┬───────┘    └──────────────────────────────────┘  │
│          │                                                   │
│   ┌──────▼───────────────────────────────────────────────┐  │
│   │              Peripheral Bus (PBUS) — TileLink         │  │
│   └──────┬────────────────────┬───────────────────────────┘  │
│          │                    │                              │
│   ┌──────▼──────┐     ┌──────▼──────────┐                  │
│   │    UART     │     │  AES-128 Accel. │                  │
│   │ 0x10020000  │     │  0x10040000     │                  │
│   │ SiFive UART │     │  AXI4-Lite      │                  │
│   └─────────────┘     └─────────────────┘                  │
└─────────────────────────────────────────────────────────────┘
```

---

## Memory map

| Base address | Size | Region | Description |
|---|---|---|---|
| `0x10020000` | 4 KB | UART | SiFive UART peripheral. TX/RX data, control, and status registers. |
| `0x10040000` | 64 B | AES accelerator | MMIO register interface for the AES-128 accelerator. |
| `0x80000000` | 256 KiB | SRAM | Boot SRAM. Firmware is loaded here by Verilator or by the bootloader. Execution starts at `0x80000000`. |
| `0x80010000` | — | Payload area | UART-loaded payloads land here and execute from this address. Lives inside the 256 KiB SRAM. |

### UART register map (`0x10020000`)

| Offset | Register | Description |
|---|---|---|
| `0x00` | `TXDATA` | Write byte to transmit. Bit 31 = TX FIFO full (read-only). |
| `0x04` | `RXDATA` | Read received byte. Bit 31 = RX FIFO empty (read-only). |
| `0x08` | `TXCTRL` | TX enable: bit 0 = `txen`. |
| `0x0C` | `RXCTRL` | RX enable: bit 0 = `rxen`. |

### AES accelerator register map (`0x10040000`)

All registers are 32 bits wide. The AES state is big-endian (FIPS-197), while RISC-V is little-endian; software must byte-swap each 32-bit word before writing.

| Offset | Register | Access | Description |
|---|---|---|---|
| `0x00` | `KEY0` | R/W | Key bytes [127:96] |
| `0x04` | `KEY1` | R/W | Key bytes [95:64] |
| `0x08` | `KEY2` | R/W | Key bytes [63:32] |
| `0x0C` | `KEY3` | R/W | Key bytes [31:0] |
| `0x10` | `DATA0` | R/W | Plaintext bytes [127:96] |
| `0x14` | `DATA1` | R/W | Plaintext bytes [95:64] |
| `0x18` | `DATA2` | R/W | Plaintext bytes [63:32] |
| `0x1C` | `DATA3` | R/W | Plaintext bytes [31:0] |
| `0x20` | `CTRL` | R/W | Control: bit 0 = `start` (rising-edge triggered) |
| `0x24` | `STATUS` | R | Status: bit 0 = `busy`, bit 1 = `data_ready` |
| `0x28` | `OUT0` | R | Ciphertext bytes [127:96] |
| `0x2C` | `OUT1` | R | Ciphertext bytes [95:64] |
| `0x30` | `OUT2` | R | Ciphertext bytes [63:32] |
| `0x34` | `OUT3` | R | Ciphertext bytes [31:0] |

**Encryption sequence from software:**

```
1. Write KEY0–KEY3     (4 × 32-bit writes to 0x10040000–0x1004000C)
2. Write DATA0–DATA3   (4 × 32-bit writes to 0x10040010–0x1004001C)
3. Write CTRL = 1      (rising edge on bit 0 triggers FSM)
4. Poll STATUS bit 1   (spin until data_ready = 1)
5. Read OUT0–OUT3      (4 × 32-bit reads from 0x10040028–0x10040034)
```

---

## Bus hierarchy

The SoC uses two bus protocols:

- **TileLink** is the native interconnect protocol of Rocket Chip and Chipyard. The Rocket Core, the memory subsystem, and the peripheral bus (PBUS) all speak TileLink natively.
- **AXI4 / AXI4-Lite** is used at the peripherals. The SRAM bank and the AES accelerator both expose AXI4 interfaces.

Chipyard provides bridge modules to cross between the two protocols:

```
Rocket Core
    │ (TileLink)
    ▼
Peripheral Bus (PBUS) — TileLink
    │
    ▼  TLFragmenter → TLToAXI4 → AXI4Buffer
    │
    ▼ (AXI4-Lite)
AES128AXI4 node  →  AES128RegisterInterface (SystemVerilog BlackBox)
```

The exact Chisel wiring in `AES128Accelerator.scala`:

```scala
pbus.coupleTo("aes128") {
  aes.node :=
  AXI4Buffer() :=
  TLToAXI4() :=
  TLFragmenter(pbus.beatBytes, pbus.blockBytes, holdFirstDeny = true) := _
}
```

- `TLFragmenter` breaks large TileLink bursts into individual beats that the AXI4 peripheral can handle.
- `TLToAXI4` translates TileLink A/D channel transactions to AXI4 AR/R/AW/W/B channels.
- `AXI4Buffer` inserts pipeline registers to cut the critical path.

---

## AES-128 accelerator

### Hardware structure

The accelerator is a SystemVerilog design instantiated as a Chisel `BlackBox`. Chisel uses `HasBlackBoxResource`/`addResource("/vsrc/...")` to include the `.sv` files from `resources/vsrc` in the generated simulation build:

```
AES128RegisterInterface   ← top-level; handles MMIO and FSM
└── AES128Core            ← 10-round AES encryption
    ├── AES128KeySchedule ← generates 11 round keys
    └── AESDatapath       ← one round of AES
        ├── SubBytes      ← S-box (lookup table)
        ├── ShiftRows     ← row permutation
        ├── MixColumns    ← GF(2⁸) column mixing
        └── AddRoundKey   ← XOR with round key
```

### Controller FSM

The register interface contains a 6-state FSM that sequences the AES core's inputs and collects its output:

```
IDLE ──(start rising edge)──► WRITE_KEY
         │
         ▼ (4 words written)
      WRITE_DATA
         │
         ▼ (4 words written)
       START   ──► writes ctrl=1 to AES core
         │
         ▼
        WAIT   ──(polls status bit 1)──►  READ
                                            │
                                            ▼ (4 output words read)
                                          IDLE
```

The FSM is implemented identically in both the TileLink wrapper (`AES128TL`) and the AXI4 wrapper (`AES128AXI4`). The two wrappers differ only in their node type (`TLRegisterNode` vs `AXI4RegisterNode`); the FSM logic is duplicated.

### BlackBox interface

```
clk    : input  Clock
rst_n  : input  Bool   (active-low reset)
addr   : input  UInt(6.W)
wdata  : input  UInt(32.W)
rdata  : output UInt(32.W)
we     : input  Bool   (write enable)
re     : input  Bool   (read enable)
ack    : output Bool   (transaction acknowledged)
```

### Endianness note

AES-128 (FIPS-197) defines state and key as big-endian byte arrays. RISC-V is little-endian. Writing a 32-bit key word without byte-swapping results in incorrect encryption. Firmware must apply `bswap32` to each 32-bit word before writing to the key and data registers:

```c
static inline uint32_t bswap32(uint32_t x) {
    return ((x & 0xFF000000u) >> 24) |
           ((x & 0x00FF0000u) >>  8) |
           ((x & 0x0000FF00u) <<  8) |
           ((x & 0x000000FFu) << 24);
}
```

This was a real bug encountered during integration: the accelerator produced wrong ciphertext until the byte-swap was added to the test firmware.

### Configuration

The peripheral is enabled and its bus type is selected via the `WithAES128` config fragment:

```scala
// useAXI4=true  → connects via AXI4-Lite (production config)
// useAXI4=false → connects directly via TileLink (for comparison)
new WithAES128(useAXI4=true, useBlackBox=true)
```

Both variants were benchmarked. The AXI4 path adds ~45 CYM cycles of overhead relative to TileLink because of the additional bridge pipeline stages.

---

## Custom ISA extensions

During CE-1114 (previous semester), the Rocket Core pipeline was modified to add 12 custom cryptographic instructions. These are executed entirely inside the processor — no MMIO, no peripheral access — which makes them faster for latency but unable to amortize the hardware cost across multiple cores or tasks.

The instructions use RISC-V's reserved `CUSTOM0`–`CUSTOM3` opcode spaces and are invoked from C via the GAS `.insn` directive:

```c
// Example: AES round instruction
#define XCRY_AES_ENC(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x73, 0x0, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))
```

The decode table entries live in `IDecode.scala`; the execution logic lives in the extended `MuxLookup` block in `ALU.scala`.

**Instruction set summary:**

| Group | Instructions |
|---|---|
| Standalone | `xcry.crc32`, `xcry.clmul` |
| SHA-256 | `xcry.sha256s0`, `xcry.sha256s1`, `xcry.sha256ch`, `xcry.sha256maj`, `xcry.sha256sig0`, `xcry.sha256sig1` |
| AES-128 | `xcry.aes_enc`, `xcry.aes_enclast`, `xcry.aes_ks1`, `xcry.aes_ks2` |

---

## Firmware infrastructure

### Entry point: `startup.S`

Every bare-metal binary (bootloader, tests, payloads) uses `startup.S` as its entry point. It does three things:

1. **Initializes the stack pointer** to `_stack_top` (defined in the linker script).
2. **Calls `main`**.
3. **Waits for the UART TX buffer to drain** via a busy-wait loop of 20,000,000 cycles, then signals the result to Verilator via the `tohost` symbol.

The `tohost` mechanism is how Verilator knows when to stop simulation. Writing `1` to `tohost` signals a passing test; writing `(exit_code << 1) | 1` signals a failure.

```asm
_start:
    la sp, _stack_top
    call main
    li t2, 20000000          # drain UART TX buffer
_delay:
    addi t2, t2, -1
    bnez t2, _delay
    beqz a0, _pass
    slli a0, a0, 1
    ori  a0, a0, 1
    la t0, tohost
    sw a0, 0(t0)             # fail: tohost = (code << 1) | 1
    j 1f
_pass:
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)             # pass: tohost = 1
1:  j 1b
```

The delay loop was added to fix a real bug: without it, the simulator exits before the last UART bytes are transmitted, causing truncated output.

### Bootloader

`bootloader.c` implements a minimal UART protocol for receiving a firmware payload at runtime:

1. Sends `'1'` on UART to signal it is ready.
2. Waits for sync byte `0xAA` from the host.
3. Receives the payload size as a 4-byte little-endian integer.
4. Receives the payload bytes and stores them at `0x80010000`.
5. Sends `'1'` to acknowledge receipt.
6. Jumps to `0x80010000` via a function pointer.

The bootloader is linked at `0x80000000` (the boot address) via `bootloader.ld`. The payload is linked at `0x80010000` via `payload.ld`. Both live in the same 256 KiB SRAM; they must not overlap.

### Linker scripts

| Script | Link address | Used for |
|---|---|---|
| `bootloader.ld` | `0x80000000` | Bootloader itself; also used for static-load tests (Mode 1) |
| `payload.ld` | `0x80010000` | UART-received payloads (Mode 2) |

---

## Design decisions and known issues

| Decision | Rationale |
|---|---|
| AXI4-Lite for AES peripheral | Matches the existing SystemVerilog register interface; avoids modifying the HDL. TileLink variant also implemented for benchmarking. |
| BlackBox for AES RTL | The AES core was designed and verified independently in SystemVerilog. Wrapping it as a Chisel BlackBox avoids rewriting correct, verified HDL. |
| 20M-cycle UART drain delay | Empirically determined value. The UART TX FIFO in the simulated SoC takes longer to drain than the time between `main` returning and the `tohost` write. Without the delay, the last test output lines are lost. |
| Byte-swap in software | The AES hardware is big-endian per FIPS-197. Rather than modifying the hardware to swap bytes, the fix was applied in firmware with `bswap32()`. This is correct and simpler. |
| Rising-edge trigger on CTRL[0] | The FSM starts on a `0→1` transition of the start bit, not on the level. This prevents the FSM from re-triggering if the firmware reads CTRL without clearing it. |
| Payload at `0x80010000` | Chosen to be 64 KiB above the bootloader base, leaving enough room for the bootloader (which is small) while staying within the 256 KiB SRAM. |
