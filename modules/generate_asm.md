# generate_asm.py

`generate_asm.py` builds a small RISC-V test program and writes it as Verilog memory-initialization lines into `memory_init.txt`.

## Purpose

The script is a quick test generator for the RISC-V processor and AES-128 SoC wrapper. It produces a short instruction stream that:

1. Loads the AES MMIO base address `0x4000_0000` into `x1`.
2. Writes test key words into the AES key registers.
3. Writes test plaintext words into the AES input registers.
4. Writes `1` to the AES control register to start encryption.
5. Waits with NOPs so the accelerator has time to finish.
6. Reads the ciphertext back into `x10` to `x13`.

## Inputs

The script does not take command-line arguments. The values are embedded directly in the file.

## Output

The script writes a file named `memory_init.txt` in the current working directory.
That file contains `Memory[...] = 8'h..;` statements that can be pasted into the instruction memory module.

## How to use

From the `modules` directory:

```powershell
python generate_asm.py
```

Then copy the generated `memory_init.txt` content into the instruction memory initialization block that your testbench uses.

## Helper functions

- `R(...)`: encodes an R-type instruction.
- `I(...)`: encodes an I-type instruction.
- `S(...)`: encodes an S-type instruction.

## Notes

- The script is intended for simulation/debug testing, not for a full assembler workflow.
- If you change the AES register map or the processor's memory map, update the offsets in this script too.
- The current version uses simple dummy key/plaintext values just to verify the end-to-end connection.
