# crt0.S -- start-up of programs loaded by the UART loader.
# Turns the FPU on (only in programs compiled for one), sets the stack (end of
# RAM), clears .bss, runs main(), then returns to the loader with a0 = main's return value and
# a1 = LOADER_RETURN_MAGIC, so the loader reports the exit code and waits for
# the next program.
#define LOADER_RETURN_MAGIC 0x4c4f4144      /* "LOAD" */
.section .text.start
.global _start
_start:
#ifdef __riscv_flen
    # Compiled with F/D (-march from the SoC's ISA, see build-payload.sh):
    # mstatus.FS = Initial. The core resets with the FPU off, and the first
    # FP instruction would trap. Without F/D the FPU stays off.
    li   t0, 0x2000
    csrs mstatus, t0
#endif
    la   sp, _stack_top
    la   t0, _bss_start
    la   t1, _bss_end
1:  bgeu t0, t1, 2f
    sd   zero, 0(t0)
    addi t0, t0, 8
    j    1b
2:  call main
    li   a1, LOADER_RETURN_MAGIC
    la   t0, _loader
    jr   t0
