# crt0.S -- start-up of programs loaded by the UART loader.
# Sets the stack (end of RAM), clears .bss, runs main(), then returns to the
# loader with a0 = main's return value and a1 = LOADER_RETURN_MAGIC, so the
# loader reports the exit code and waits for the next program.
#define LOADER_RETURN_MAGIC 0x4c4f4144      /* "LOAD" */
.section .text.start
.global _start
_start:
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
