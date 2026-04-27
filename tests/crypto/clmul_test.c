#include <stdio.h>
#include <stdint.h>

// CUSTOM1_RD_RS1_RS2: opcode=0101011, funct3=111
#define XCRY_CLMUL(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x2b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

// CLMUL en software
uint64_t clmul_sw(uint32_t a, uint32_t b) {
    uint64_t res = 0;
    for (int i = 0; i < 32; i++) {
        if ((b >> i) & 1)
            res ^= ((uint64_t)a << i);
    }
    return res;
}

int main() {
    struct { uint32_t a, b; } tests[] = {
        {0x00000001, 0x00000001},
        {0x00000003, 0x00000003},
        {0x12345678, 0xDEADBEEF},
        {0xFFFFFFFF, 0xFFFFFFFF},
    };
    int passed = 0, failed = 0;

    for (int i = 0; i < 4; i++) {
        uint64_t a = tests[i].a;
        uint64_t b = tests[i].b;
        uint64_t hw_result = 0;
        uint64_t sw_result = clmul_sw(tests[i].a, tests[i].b);

        XCRY_CLMUL(hw_result, a, b);

        if (hw_result == sw_result) {
            printf("PASS: clmul(0x%08X, 0x%08X) = 0x%016lX\n",
                   tests[i].a, tests[i].b, sw_result);
            passed++;
        } else {
            printf("FAIL: clmul(0x%08X, 0x%08X): hw=0x%016lX sw=0x%016lX\n",
                   tests[i].a, tests[i].b, hw_result, sw_result);
            failed++;
        }
    }
    printf("\n%d passed, %d failed\n", passed, failed);
    return failed;
}
