#!/usr/bin/env bash
# xcry.crc32, xcry.clmul and the SHA-256 instructions against software references (xcry_misc.c).
source "$(dirname "$0")/lib.sh"
run_elf xcry_misc
