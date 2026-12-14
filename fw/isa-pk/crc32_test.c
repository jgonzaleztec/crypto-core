#include <stdio.h>
#include <stdint.h>

// CUSTOM1_RD_RS1: opcode=0101011, funct3=010
#define XCRY_CRC32(rd, rs1) \
    __asm__ volatile (".insn r 0x2b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// CRC32 en software para verificacion
uint32_t crc32_sw(uint32_t data) {
    uint32_t crc = data;
    for (int i = 0; i < 32; i++) {
        if (crc & 1) crc = (crc >> 1) ^ 0xEDB88320;
        else         crc = (crc >> 1);
    }
    return crc;
}

int main() {
    uint32_t test_values[] = {0x12345678, 0xDEADBEEF, 0x00000001, 0xFFFFFFFF};
    int passed = 0, failed = 0;

    for (int i = 0; i < 4; i++) {
        uint64_t input = test_values[i];
        uint64_t hw_result = 0;
        uint32_t sw_result = crc32_sw(test_values[i]);

        XCRY_CRC32(hw_result, input);

        if ((uint32_t)hw_result == sw_result) {
            printf("PASS: crc32(0x%08X) = 0x%08X\n", test_values[i], sw_result);
            passed++;
        } else {
            printf("FAIL: crc32(0x%08X): hw=0x%08X sw=0x%08X\n",
                   test_values[i], (uint32_t)hw_result, sw_result);
            failed++;
        }
    }
    printf("\n%d passed, %d failed\n", passed, failed);
    return failed;
}
