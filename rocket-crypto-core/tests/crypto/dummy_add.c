#include <stdio.h>
#include <stdint.h>

// CUSTOM0_RD_RS1_RS2: opcode=0001011, funct3=111
// Formato: .insn r opcode, funct3, funct7, rd, rs1, rs2
#define XCRY_ADD(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

int main() {
    uint64_t a = 5, b = 3, result = 0;
    XCRY_ADD(result, a, b);
    
    if (result == 8) {
        printf("PASS: xcry.add(%lu, %lu) = %lu\n", a, b, result);
        return 0;
    } else {
        printf("FAIL: xcry.add(%lu, %lu) = %lu (esperado 8)\n", a, b, result);
        return 1;
    }
}
