#include <stdio.h>
#include <stdint.h>

// CUSTOM0_RD_RS1_RS2: opcode=0001011, funct3=111
// rs1[63:32]=acumulador, rs1[31:0]=A, rs2[31:0]=B
// rd = acumulador + A*B
#define XCRY_MAC(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

uint32_t mac_sw(uint32_t acc, uint32_t a, uint32_t b) {
    return acc + (a * b);
}

int main() {
    // {acc, a}, b, expected
    struct { uint32_t acc, a, b; } tests[] = {
        {0x00000000, 0x00000003, 0x00000004},  // 0 + 3*4 = 12
        {0x00000010, 0x00000005, 0x00000005},  // 16 + 5*5 = 41
        {0x000000FF, 0x00000010, 0x00000010},  // 255 + 16*16 = 511
        {0x12345678, 0x00001234, 0x00005678},  // custom
    };
    int passed = 0, failed = 0;

    for (int i = 0; i < 4; i++) {
        uint32_t acc = tests[i].acc;
        uint32_t a   = tests[i].a;
        uint32_t b   = tests[i].b;

        // empacar acc en bits altos de rs1
        uint64_t rs1 = ((uint64_t)acc << 32) | (uint64_t)a;
        uint64_t rs2 = (uint64_t)b;
        uint64_t hw_result = 0;

        XCRY_MAC(hw_result, rs1, rs2);

        uint32_t sw_result = mac_sw(acc, a, b);

        if ((uint32_t)hw_result == sw_result) {
            printf("PASS: mac(%u, %u, %u) = %u\n", acc, a, b, sw_result);
            passed++;
        } else {
            printf("FAIL: mac(%u, %u, %u): hw=%u sw=%u\n",
                   acc, a, b, (uint32_t)hw_result, sw_result);
            failed++;
        }
    }
    printf("\n%d passed, %d failed\n", passed, failed);
    return failed;
}
