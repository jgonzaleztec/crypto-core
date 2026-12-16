# start.S -- entry of the UART loader (0x8000_0000, where the boot ROM jumps).
# Also entered when a loaded program returns (sw/payload/crt0.S), with a0 =
# exit code and a1 = LOADER_RETURN_MAGIC; both are passed on to loader_main().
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
2:  call loader_main
3:  j    3b
