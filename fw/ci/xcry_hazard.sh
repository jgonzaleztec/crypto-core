#!/usr/bin/env bash
# Operand hazards of the single-source xcry instructions: rs1 not written by the previous instruction (xcry_hazard.c).
source "$(dirname "$0")/lib.sh"
run_elf xcry_hazard
