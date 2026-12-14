#!/usr/bin/env bash
# AES accelerator over AXI4-Lite: ciphertext of three NIST vectors (aes_accel.c).
source "$(dirname "$0")/lib.sh"
run_elf aes_accel
