# AES-128-HWAcelerator
This project focuses on the development of a hardware accelerator for the AES-128 encryption algorithm. The proposed design is intended to be integrated as a cryptographic peripheral within a RISC-V–based system, aiming to enhance performance and strengthen the security of data processing operations.

## Run tests

From the repository root, run:

```bash
python -m unittest discover "AES-128_Accelerator/Python Model/Tests/datapath_test" -v
```

## Test vector reference

Expected outputs in known-vector tests are taken from NIST FIPS-197 (Advanced Encryption Standard), Appendix C.

Reference document: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.197.pdf

## Run Verilog simulations with Icarus Verilog

From the repository root:

```powershell
./modules/aes_128/verilog/run_iverilog.ps1
```

Run one testbench only:

```powershell
./modules/aes_128/verilog/run_iverilog.ps1 -Testbench AddRoundKey_tb
```

Outputs and logs are written to:

`modules/aes_128/verilog/simulation/iverilog`
