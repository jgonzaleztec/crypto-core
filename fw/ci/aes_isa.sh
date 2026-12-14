#!/usr/bin/env bash
# AES-128 with the xcry.aes_* instructions: ciphertext of three NIST vectors (aes_isa.c).
source "$(dirname "$0")/lib.sh"
run_elf aes_isa
