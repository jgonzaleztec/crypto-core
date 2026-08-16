#include <stdio.h>
#include <stdint.h>

// CUSTOM2_RD_RS1: opcode=1011011, funct3=110
#define XCRY_SHA256S1(rd, rs1) \
    __asm__ volatile (".insn r 0x5b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256 Sigma1 en software
uint32_t sha256_s1_sw(uint32_t e) {
    uint32_t r6  = (e >> 6)  | (e << 26);
    uint32_t r11 = (e >> 11) | (e << 21);
    uint32_t r25 = (e >> 25) | (e << 7);
    return r6 ^ r11 ^ r25;
}

int main() {
    uint32_t test_values[] = {0x12345678, 0xDEADBEEF, 0x00000001, 0xFFFFFFFF};
    int passed = 0, failed = 0;

    for (int i = 0; i < 4; i++) {
        uint64_t input = test_values[i];
        uint64_t hw_result = 0;
        uint32_t sw_result = sha256_s1_sw(test_values[i]);

        XCRY_SHA256S1(hw_result, input);

        if ((uint32_t)hw_result == sw_result) {
            printf("PASS: sha256s1(0x%08X) = 0x%08X\n", test_values[i], sw_result);
            passed++;
        } else {
            printf("FAIL: sha256s1(0x%08X): hw=0x%08X sw=0x%08X\n",
                   test_values[i], (uint32_t)hw_result, sw_result);
            failed++;
        }
    }
    printf("\n%d passed, %d failed\n", passed, failed);
    return failed;
}
