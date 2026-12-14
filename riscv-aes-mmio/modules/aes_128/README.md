# AES-128-HWAcelerator
This project focuses on the development of a hardware accelerator for the AES-128 encryption algorithm. The proposed design is intended to be integrated as a cryptographic peripheral within a RISC-V–based system, aiming to enhance performance and strengthen the security of data processing operations.

## Run tests

From the root of `crypto-core`, `scripts/test-aes-standalone.sh` runs both the Python model tests and every RTL testbench (requires `python3` and `iverilog`).

Python model only:

```bash
cd riscv-aes-mmio/modules/aes_128/model
python3 -m unittest discover -s tests/datapath_test -v
python3 -m unittest discover -s tests/register_interface_test -v
```

## Test vector reference

Expected outputs in known-vector tests are taken from NIST FIPS-197 (Advanced Encryption Standard), Appendix C.

Reference document: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.197.pdf

## Run Verilog simulations with Icarus Verilog

On Linux/WSL, use `scripts/test-aes-standalone.sh` (see above), or one testbench by hand:

```bash
cd riscv-aes-mmio/modules/aes_128/verilog
iverilog -g2012 -o /tmp/tb.out src/*.sv tb/AES128Core_tb.sv && vvp /tmp/tb.out
```

On Windows (PowerShell), from `riscv-aes-mmio/modules/aes_128/verilog/`:

```powershell
./run_iverilog.ps1                         # all testbenches
./run_iverilog.ps1 -Testbench AddRoundKey_tb
```

Outputs and logs are written to `simulation/iverilog/`.

## Relation to the Chipyard SoC

`verilog/src/` holds the canonical RTL. The SoC (`chipyard/` submodule) uses an identical copy in `chipyard/generators/chipyard/src/main/resources/vsrc/`; keep the two in sync.
