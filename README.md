# RISC-V Cryptographic Core Extensions

A custom RISC-V processor with five specialized cryptographic instructions implemented on top of the Rocket Core, developed as part of the CE-1114 Computer Engineering Application Project at Instituto Tecnológico de Costa Rica.

---

## Project description

Modern processors rely on software implementations for cryptographic operations, which requires executing dozens of basic instructions per operation. This project explores how extending the RISC-V ISA with dedicated hardware instructions can improve the efficiency of cryptographic operations.

Five custom instructions were designed, integrated into the Rocket Core decoder and ALU, and validated through RTL simulation using Verilator. The approach is architectural — the instructions are integrated at the ISA and decoding level, with functional simulation models verifying correct execution.

**Institution:** Instituto Tecnológico de Costa Rica  
**Supervisor:** Jefferson Gonzalez Gomez, Ph.D.  
**Project period:** February – June 2026

---

## Repository structure

The file paths in this repository mirror the exact location of each file inside a Chipyard installation. This makes it straightforward for anyone to apply the changes to their own Chipyard setup.

```
crypto-core/
├── generators/
│   └── rocket-chip/
│       └── src/
│           └── main/
│               └── scala/
│                   └── rocket/
│                       ├── ALU.scala       ← cryptographic logic added here
│                       └── IDecode.scala   ← custom instructions registered here
├── tests/
│   └── crypto/
│       ├── mac_test.c
│       ├── crc32_test.c
│       ├── clmul_test.c
│       ├── sha256s1_test.c
│       └── aes_sbox_test.c
└── README.md
```

---

## Key concepts

### What is Chipyard?

Chipyard is an open-source framework developed at UC Berkeley for designing, simulating, and testing RISC-V-based SoCs. It integrates multiple open-source tools including the Rocket Core (an in-order 64-bit RISC-V processor), Verilator (for RTL simulation), and a complete toolchain for compiling and running RISC-V programs.

In this project, Chipyard serves as the simulation environment. The Rocket Core was modified at the hardware description level to support new cryptographic instructions, and Verilator was used to compile the modified hardware into a cycle-accurate simulator.

### What is Chisel and Scala?

Chisel (Constructing Hardware in a Scala Embedded Language) is a hardware description language embedded in Scala. Instead of writing Verilog or VHDL directly, hardware designers write Chisel code in Scala, which then generates synthesizable Verilog.

The Rocket Core is written entirely in Chisel/Scala. This means that modifying the processor — adding new instructions, changing the ALU — is done by editing `.scala` files, not `.v` files. When the project is compiled, Chisel generates the corresponding Verilog, which Verilator then compiles into a C++ simulator.

### How RISC-V custom instructions work

The RISC-V specification reserves four opcode spaces (`custom-0` through `custom-3`) specifically for vendor or project-defined instructions. Each space supports multiple instruction formats (with or without destination and source registers). This project uses those reserved opcodes to define five new instructions without conflicting with the standard RISC-V ISA.

---

## Implemented instructions

| Instruction | Opcode | Format | Operation |
|---|---|---|---|
| `xcry.mac` | CUSTOM0_RD_RS1_RS2 | rd, rs1, rs2 | `rd = rs1[63:32] + rs1[31:0] * rs2[31:0]` |
| `xcry.crc32` | CUSTOM1_RD_RS1 | rd, rs1 | CRC32 of rs1 using polynomial 0xEDB88320 |
| `xcry.clmul` | CUSTOM1_RD_RS1_RS2 | rd, rs1, rs2 | Carry-less multiplication in GF(2) |
| `xcry.sha256s1` | CUSTOM2_RD_RS1 | rd, rs1 | SHA-256 Σ1: ROTR(e,6) ⊕ ROTR(e,11) ⊕ ROTR(e,25) |
| `xcry.aes_sbox` | CUSTOM3_RD_RS1 | rd, rs1 | AES SubBytes on all 4 bytes of rs1 |

**Note on `xcry.mac`:** The accumulator is passed in the upper 32 bits of `rs1`, and the first operand in the lower 32 bits. This convention allows a full multiply-accumulate in a single instruction without modifying the two-input ALU pipeline.

---

## Modified files

### `generators/rocket-chip/src/main/scala/rocket/ALU.scala`

This file defines the Arithmetic Logic Unit of the Rocket Core. Two types of changes were made:

**Function code definitions** (lines 44–48): Five new function codes were added to the `ALU` object, extending the existing set of operations.

```scala
def FN_CRC32    = 20.U
def FN_SHA256S1 = 21.U
def FN_AES_SBOX = 22.U
def FN_MAC      = 23.U
def FN_CLMUL    = 24.U
```

**Operation logic** (lines 178–240): Each function code maps to a hardware implementation inside the `MuxLookup` that selects the ALU output. The implementations are:

- `FN_CLMUL` (line 180): carry-less multiply using a fold over 32 bits with XOR reduction
- `FN_MAC` (line 186): extracts accumulator from `in1[63:32]`, multiplies `in1[31:0] * in2[31:0]`, adds accumulator
- `FN_AES_SBOX` (line 194): 256-entry S-Box ROM implemented as a `VecInit`, applied byte-by-byte to all four bytes of `in1`
- `FN_SHA256S1` (line 219): three right-rotations (6, 11, 25) XORed together
- `FN_CRC32` (line 226): 32-iteration bit-serial CRC using the Ethernet polynomial

### `generators/rocket-chip/src/main/scala/rocket/IDecode.scala`

This file contains the instruction decoder for the Rocket Core. The `IDecode` class holds a table that maps instruction bit patterns to control signals for the pipeline.

**Custom instruction entries** (lines 124–128): Five entries were added to the decode table inside the `IDecode` class, each specifying the instruction encoding, which registers are read and written, and which ALU function to invoke.

```scala
CUSTOM0_RD_RS1_RS2 -> List(Y,N,N,N,N,N,Y,Y, A2_RS2,  A1_RS1, IMM_X, DW_XPR, FN_MAC,      ...)
CUSTOM1_RD_RS1     -> List(Y,N,N,N,N,N,N,Y, A2_ZERO, A1_RS1, IMM_X, DW_XPR, FN_CRC32,    ...)
CUSTOM1_RD_RS1_RS2 -> List(Y,N,N,N,N,N,Y,Y, A2_RS2,  A1_RS1, IMM_X, DW_XPR, FN_CLMUL,   ...)
CUSTOM2_RD_RS1     -> List(Y,N,N,N,N,N,N,Y, A2_ZERO, A1_RS1, IMM_X, DW_XPR, FN_SHA256S1, ...)
CUSTOM3_RD_RS1     -> List(Y,N,N,N,N,N,N,Y, A2_ZERO, A1_RS1, IMM_X, DW_XPR, FN_AES_SBOX, ...)
```

---

## Setting up Chipyard

These steps reproduce the environment used to develop and test this project.

**Prerequisites:** Ubuntu 20.04 or later, git, conda (Miniconda or Anaconda).

```bash
# Clone Chipyard
git clone https://github.com/ucb-bar/chipyard.git
cd chipyard

# Initialize conda environment (step 1 only)
./scripts/build-setup.sh

# If the conda environment already exists, activate it and skip step 1
source env.sh
export PATH=/path/to/chipyard/.conda-env/riscv-tools/bin:$PATH
export RISCV=/path/to/chipyard/.conda-env/riscv-tools
```

**Apply the modifications from this repository:**

```bash
# Copy modified files into Chipyard
cp generators/rocket-chip/src/main/scala/rocket/ALU.scala \
   /path/to/chipyard/generators/rocket-chip/src/main/scala/rocket/ALU.scala

cp generators/rocket-chip/src/main/scala/rocket/IDecode.scala \
   /path/to/chipyard/generators/rocket-chip/src/main/scala/rocket/IDecode.scala
```

**Build the Verilator simulator:**

```bash
cd /path/to/chipyard/sims/verilator
make CONFIG=RocketConfig
```

This step takes between 30 minutes and 2 hours depending on the machine. It compiles the modified Rocket Core from Chisel to Verilog and then to a C++ simulator binary.

---

## Running the tests

Each test compiles a C program that calls a custom instruction via inline assembly, runs the same operation in software, and compares the results.

**Compile a test:**

```bash
riscv64-unknown-elf-gcc -O0 -static -march=rv64gc -mabi=lp64d \
  -o tests/crypto/crc32_test \
  tests/crypto/crc32_test.c
```

**Run a test in the simulator:**

```bash
cd /path/to/chipyard/sims/verilator
./simulator-chipyard.harness-RocketConfig pk \
  /path/to/test_binary
```

**Expected output (example for CRC32):**

```
[UART] UART0 is here (stdin/stdout).
PASS: crc32(0x12345678) = 0x8E2958CE
PASS: crc32(0xDEADBEEF) = 0x3B1EBF03
PASS: crc32(0x00000001) = 0xB8BC6765
PASS: crc32(0xFFFFFFFF) = 0xDEBB20E3

4 passed, 0 failed
```

Run the same steps for each test file: `mac_test.c`, `clmul_test.c`, `sha256s1_test.c`, `aes_sbox_test.c`.

---

## Adding a new instruction

Follow these steps to add a new custom instruction to the Rocket Core.

### Step 1 — Choose an opcode

Open `generators/rocket-chip/src/main/scala/rocket/CustomInstructions.scala` and pick an unused `CUSTOM*` variant. The format `CUSTOM{0-3}_RD_RS1_RS2` supports two source registers and a destination. `CUSTOM{0-3}_RD_RS1` supports one source register and a destination.

### Step 2 — Define the function code in `ALU.scala`

Add a new function code constant after the existing ones:

```scala
def FN_MY_INSTRUCTION = 25.U
```

### Step 3 — Implement the logic in `ALU.scala`

Inside the `MuxLookup` block (around line 178), add a new case:

```scala
FN_MY_INSTRUCTION -> {
  // io.in1 = rs1, io.in2 = rs2
  val result = io.in1 ^ io.in2  // example: XOR
  result
},
```

### Step 4 — Register the instruction in `IDecode.scala`

Inside the `IDecode` class decode table (around line 124), add a new entry before the closing `))`:

```scala
CUSTOM{N}_RD_RS1_RS2 -> List(Y,N,N,N,N,N,Y,Y, A2_RS2, A1_RS1, IMM_X, DW_XPR, FN_MY_INSTRUCTION, N,M_X,N,N,N,N,N,N,Y,CSR.N,N,N,N,N),
```

Use `A2_ZERO` and remove the RS2 read flag if the instruction only needs one source register.

### Step 5 — Rebuild the simulator

```bash
rm -f /path/to/chipyard/.classpath_cache/*.jar
cd /path/to/chipyard/sims/verilator
make clean CONFIG=RocketConfig
make CONFIG=RocketConfig
```

### Step 6 — Write and run a test

Use inline assembly with the `.insn` directive to call your instruction from C:

```c
// Replace opcode, funct3 with values matching your chosen CUSTOM variant
#define XCRY_MY_INSTR(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))
```

Compile with the RISC-V toolchain and run in the simulator as shown in the testing section above.

---

## Reference

- [Chipyard documentation](https://chipyard.readthedocs.io)
- [RISC-V ISA specification](https://riscv.org/technical/specifications/)
- [Rocket Chip generator](https://github.com/chipsalliance/rocket-chip)
- [Chisel hardware construction language](https://www.chisel-lang.org)
