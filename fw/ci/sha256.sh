#!/usr/bin/env bash
# SHA-256 with the xcry.sha256* instructions: digests of three FIPS 180-2 vectors (sha256.c).
source "$(dirname "$0")/lib.sh"
run_elf sha256
