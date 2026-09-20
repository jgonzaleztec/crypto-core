.section .text.start
.global _start
_start:
    la sp, _stack_top
    call main
    # a0 tiene el valor de retorno de main
    # si a0 == 0 → PASS (tohost = 1)
    # si a0 != 0 → FAIL (tohost = (a0 << 1) | 1)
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
