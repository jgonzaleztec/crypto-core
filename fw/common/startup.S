.section .text.start
.global _start
_start:
    la sp, _stack_top
    call main
    # Delay so the UART can drain its buffer.
    # 20M iterations by default; in Verilator that takes tens of minutes.
    # For fast simulation: -DUART_DRAIN_ITERS=200000 (enough to drain the FIFO).
#ifndef UART_DRAIN_ITERS
#define UART_DRAIN_ITERS 20000000
#endif
    li t2, UART_DRAIN_ITERS
_delay:
    addi t2, t2, -1
    bnez t2, _delay
    # Report result
    beqz a0, _pass
    slli a0, a0, 1
    ori  a0, a0, 1
    la t0, tohost
    sw a0, 0(t0)
    j 1f
_pass:
    la t0, tohost
    li t1, 1
    sw t1, 0(t0)
1:  j 1b

.section .tohost,"aw",@progbits
.global tohost
.global fromhost
tohost:   .dword 0
fromhost: .dword 0
