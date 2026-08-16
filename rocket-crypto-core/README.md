# RISC-V Cryptographic Core Extensions

A custom RISC-V processor with twelve specialized cryptographic instructions implemented on top of the Rocket Core, developed as part of the CE-1114 Computer Engineering Application Project at Instituto Tecnológico de Costa Rica.

---

## Project description

Modern processors rely on software implementations for cryptographic operations, which requires executing dozens of basic instructions per operation. This project explores how extending the RISC-V ISA with dedicated hardware instructions can improve the efficiency of cryptographic operations.

Twelve custom instructions were designed, integrated into the Rocket Core decoder and ALU, and validated through RTL simulation using Verilator. The approach is architectural — the instructions are integrated at the ISA and decoding level, with functional simulation models verifying correct execution. The project demonstrates a complete SHA-256 hash and AES-128 encryption using only the custom instructions, validated against NIST reference vectors.

**Institution:** Instituto Tecnológico de Costa Rica  
**Supervisor:** Jeferson Gonzalez Gomez, Ph.D.  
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
│                       ├── IDecode.scala   ← custom instructions registered here
│                       └── *.scala         ← remaining Rocket Core source files
├── tests/
│   └── crypto/
│       ├── crc32_test.c
│       ├── clmul_test.c
│       ├── sha256_test.c
│       ├── sha256_full_test.c
│       ├── aes_test.c
│       └── aes_full_test.c
└── README.md
```

---

## Key concepts

### What is Chipyard?

Chipyard is an open-source framework developed at UC Berkeley for designing, simulating, and testing RISC-V-based SoCs. It integrates multiple open-source tools including the Rocket Core (an in-order 64-bit RISC-V processor), Verilator (for RTL simulation), and a complete toolchain for compiling and running RISC-V programs.

In this project, Chipyard serves as the simulation environment. The Rocket Core was modified at the hardware description level to support new cryptographic instructions, and Verilator was used to compile the modified hardware into a cycle-accurate simulator.

### What is Chisel and Scala?

Chisel (Constructing Hardware in a Scala Embedded Language) is a hardware description language embedded in Scala. Instead of writing Verilog or VHDL directly, hardware designers write Chisel code in Scala, which then generates synthesizable Verilog.

The Rocket Core is written entirely in Chisel/Scala. This means that modifying the processor — adding new instructions, changing the ALU — is done by editing `.scala` files, not `.v` files. When the project is compiled, Chisel generates the corresponding Verilog, which Verilator then compiles into a C++ simulator binary.

### How RISC-V custom instructions work

The RISC-V specification reserves four opcode spaces (`custom-0` through `custom-3`) specifically for vendor or project-defined instructions. Each space supports multiple instruction formats (with or without destination and source registers). This project uses those reserved opcodes to define twelve new instructions without conflicting with the standard RISC-V ISA.

### How instructions are invoked from C

Instructions are called from C using inline assembly with the `.insn` directive from GAS (GNU Assembler). This directive allows encoding arbitrary instruction formats without requiring toolchain modifications:

```c
#define XCRY_CRC32(rd, rs1) \
    __asm__ volatile (".insn r 0x2b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))
```

The `.insn r opcode, funct3, funct7, rd, rs1, rs2` syntax tells the assembler to construct a type-R instruction with the specified fields. GCC assigns registers automatically.

---

## Implemented instructions

### Standalone cryptographic primitives

| Instruction | Opcode | Format | Operation |
|---|---|---|---|
| `xcry.crc32` | CUSTOM1_RD_RS1 | rd, rs1 | CRC32 of rs1 using polynomial 0xEDB88320 |
| `xcry.clmul` | CUSTOM1_RD_RS1_RS2 | rd, rs1, rs2 | Carry-less multiplication in GF(2) |

### SHA-256 instructions

Six instructions implement the complete SHA-256 compression function:

| Instruction | Opcode | Format | Operation |
|---|---|---|---|
| `xcry.sha256s1` | CUSTOM2_RD_RS1 | rd, rs1 | S1(e) = ROTR(e,6) XOR ROTR(e,11) XOR ROTR(e,25) |
| `xcry.sha256s0` | CUSTOM0_RD_RS1 | rd, rs1 | S0(a) = ROTR(a,2) XOR ROTR(a,13) XOR ROTR(a,22) |
| `xcry.sha256ch` | CUSTOM0_RD_RS1_RS2 | rd, rs1, rs2 | Ch(e,f,g) = (e AND f) XOR (NOT e AND g); rs2[63:32]=g, rs2[31:0]=f |
| `xcry.sha256maj` | CUSTOM2_RD_RS1_RS2 | rd, rs1, rs2 | Maj(a,b,c) = (a AND b) XOR (a AND c) XOR (b AND c); rs2[63:32]=c, rs2[31:0]=b |
| `xcry.sha256sig0` | CUSTOM0_RD | rd, rs1 | sig0(x) = ROTR(x,7) XOR ROTR(x,18) XOR SHR(x,3) |
| `xcry.sha256sig1` | CUSTOM2_RD | rd, rs1 | sig1(x) = ROTR(x,17) XOR ROTR(x,19) XOR SHR(x,10) |

Together these six instructions implement a complete SHA-256 hash. Validated against the NIST test vector: SHA-256("abc") = `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`.

### AES-128 instructions

Four instructions implement AES-128 encryption following the same architectural pattern as the RISC-V Zkn extension:

| Instruction | Opcode | Format | Operation |
|---|---|---|---|
| `xcry.aes_enc` | CUSTOM3_RD_RS1_RS2 | rd, rs1, rs2 | AES round: SubBytes + ShiftRows + MixColumns on col0,col1 |
| `xcry.aes_enclast` | CUSTOM1_RD | rd, rs1, rs2 | AES final round: SubBytes + ShiftRows on col0,col1 |
| `xcry.aes_ks1` | CUSTOM3_RD_RS1 | rd, rs1 | Key schedule step 1: RotWord + SubWord + Rcon; rs1[35:32]=round |
| `xcry.aes_ks2` | CUSTOM3_RD | rd, rs1, rs2 | Key schedule step 2: XOR word expansion |

Each encryption round requires two calls to `xcry.aes_enc` with rs1 and rs2 swapped to process all four AES columns. Validated against the NIST AES-128 test vector: key=`000102...0f`, plaintext=`00112233...ff`, ciphertext=`69c4e0d86a7b0430d8cdb78070b4c55a`.

---

## Modified files

### `generators/rocket-chip/src/main/scala/rocket/ALU.scala`

This file defines the Arithmetic Logic Unit of the Rocket Core. Two types of changes were made:

**ALU size extension**: The function code field was extended from 5 to 6 bits to accommodate the new codes:

```scala
val SZ_ALU_FN = 6
def FN_X      = BitPat("b??????")
```

**Function code definitions**: Twelve new function codes were added:

```scala
def FN_CRC32       = 20.U
def FN_SHA256S1    = 21.U
def FN_CLMUL       = 22.U
def FN_SHA256S0    = 23.U
def FN_SHA256CH    = 27.U
def FN_SHA256MAJ   = 32.U
def FN_SHA256SIG0  = 33.U
def FN_SHA256SIG1  = 34.U
def FN_AES_ENC     = 35.U
def FN_AES_ENCLAST = 36.U
def FN_AES_KS1     = 37.U
def FN_AES_KS2     = 38.U
```

**Operation logic**: Each function code maps to a hardware implementation inside the `MuxLookup` that selects the ALU output.

### `generators/rocket-chip/src/main/scala/rocket/IDecode.scala`

This file contains the instruction decoder for the Rocket Core. Twelve entries were added to the decode table inside the `IDecode` class, each specifying the instruction encoding, which registers are read and written, and which ALU function to invoke.

---

## Setting up Chipyard

**Prerequisites:** Ubuntu 20.04 or later, git, conda (Miniconda or Anaconda).

```bash
git clone https://github.com/ucb-bar/chipyard.git
cd chipyard
source env.sh
export PATH=/path/to/chipyard/.conda-env/riscv-tools/bin:$PATH
export RISCV=/path/to/chipyard/.conda-env/riscv-tools
```

**Apply the modifications from this repository:**

```bash
cp -r generators/rocket-chip/src/main/scala/rocket/ \
      /path/to/chipyard/generators/rocket-chip/src/main/scala/
```

**Build the Verilator simulator:**

```bash
cd /path/to/chipyard/sims/verilator
make CONFIG=RocketConfig
```

This step takes between 30 minutes and 2 hours depending on the machine.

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
./simulator-chipyard.harness-RocketConfig pk_custom \
  /path/to/test_binary
```

**Test results (all passing):**

| Test | Result |
|---|---|
| crc32_test | 4 passed, 0 failed |
| clmul_test | 4 passed, 0 failed |
| sha256_test | 6 passed, 0 failed |
| aes_test | 5 passed, 0 failed |
| sha256_full_test | PASS — SHA-256("abc") matches NIST |
| aes_full_test | PASS — AES-128 NIST vector matches |

Total: 21 test cases, all passing.

---

## Adding a new instruction

### Step 1 — Choose an opcode

Pick an unused `CUSTOM*` variant from `CustomInstructions.scala`.

### Step 2 — Define the function code in `ALU.scala`

```scala
def FN_MY_INSTRUCTION = 39.U
```

### Step 3 — Implement the logic in `ALU.scala`

Inside the `MuxLookup` block, add a new case:

```scala
FN_MY_INSTRUCTION -> {
  val result = io.in1 ^ io.in2
  result
},
```

### Step 4 — Register the instruction in `IDecode.scala`

Inside the `IDecode` class decode table, add an entry before the closing `))`:

```scala
CUSTOM{N}_RD_RS1_RS2 -> List(Y,N,N,N,N,N,Y,Y, A2_RS2, A1_RS1, IMM_X, DW_XPR, FN_MY_INSTRUCTION, N,M_X,N,N,N,N,N,N,Y,CSR.N,N,N,N,N),
```

### Step 5 — Rebuild the simulator

```bash
rm -f /path/to/chipyard/.classpath_cache/*.jar
cd /path/to/chipyard/sims/verilator
make clean CONFIG=RocketConfig
make CONFIG=RocketConfig
```

### Step 6 — Write and run a test

```c
#define XCRY_MY_INSTR(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))
```

---

## Reference

- [Chipyard documentation](https://chipyard.readthedocs.io)
- [RISC-V ISA specification](https://riscv.org/technical/specifications/)
- [Rocket Chip generator](https://github.com/chipsalliance/rocket-chip)
- [Chisel hardware construction language](https://www.chisel-lang.org)
- [RISC-V Cryptography Extensions (Zkn)](https://github.com/riscv/riscv-crypto)
