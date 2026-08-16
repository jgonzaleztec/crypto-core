#include <stdio.h>
#include <stdint.h>

// SHA256S1: CUSTOM2_RD_RS1, opcode=1011011, funct3=110
#define XCRY_SHA256S1(rd, rs1) \
    __asm__ volatile (".insn r 0x5b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256S0: CUSTOM0_RD_RS1, opcode=0001011, funct3=110
#define XCRY_SHA256S0(rd, rs1) \
    __asm__ volatile (".insn r 0x0b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256CH: CUSTOM0_RD_RS1_RS2, opcode=0001011, funct3=111
// rs2[63:32]=g, rs2[31:0]=f
#define XCRY_SHA256CH(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

// SHA256MAJ: CUSTOM2_RD_RS1_RS2, opcode=1011011, funct3=111
// rs2[63:32]=c, rs2[31:0]=b
#define XCRY_SHA256MAJ(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x5b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

// SHA256SIG0: CUSTOM0_RD, opcode=0001011, funct3=100
#define XCRY_SHA256SIG0(rd, rs1) \
    __asm__ volatile (".insn r 0x0b, 0x4, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256SIG1: CUSTOM2_RD, opcode=1011011, funct3=100
#define XCRY_SHA256SIG1(rd, rs1) \
    __asm__ volatile (".insn r 0x5b, 0x4, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// Software reference
uint32_t rotr(uint32_t x, int n) { return (x >> n) | (x << (32-n)); }

uint32_t sha256s1_sw(uint32_t e) { return rotr(e,6) ^ rotr(e,11) ^ rotr(e,25); }
uint32_t sha256s0_sw(uint32_t a) { return rotr(a,2) ^ rotr(a,13) ^ rotr(a,22); }
uint32_t sha256ch_sw(uint32_t e, uint32_t f, uint32_t g) { return (e&f) ^ (~e&g); }
uint32_t sha256maj_sw(uint32_t a, uint32_t b, uint32_t c) { return (a&b) ^ (a&c) ^ (b&c); }
uint32_t sha256sig0_sw(uint32_t x) { return rotr(x,7) ^ rotr(x,18) ^ (x>>3); }
uint32_t sha256sig1_sw(uint32_t x) { return rotr(x,17) ^ rotr(x,19) ^ (x>>10); }

int passed = 0, failed = 0;

void check(const char* name, uint32_t hw, uint32_t sw) {
    if (hw == sw) {
        printf("PASS: %s = 0x%08X\n", name, sw);
        passed++;
    } else {
        printf("FAIL: %s hw=0x%08X sw=0x%08X\n", name, hw, sw);
        failed++;
    }
}

int main() {
    uint32_t a = 0x12345678, b = 0xDEADBEEF, c = 0xCAFEBABE;
    uint64_t hw = 0;

    // SHA256S1
    XCRY_SHA256S1(hw, (uint64_t)a);
    check("sha256s1(0x12345678)", (uint32_t)hw, sha256s1_sw(a));

    // SHA256S0
    XCRY_SHA256S0(hw, (uint64_t)a);
    check("sha256s0(0x12345678)", (uint32_t)hw, sha256s0_sw(a));

    // SHA256CH: e=a, f=b, g=c
    uint64_t rs2_ch = ((uint64_t)c << 32) | (uint64_t)b;
    XCRY_SHA256CH(hw, (uint64_t)a, rs2_ch);
    check("sha256ch(a,b,c)", (uint32_t)hw, sha256ch_sw(a, b, c));

    // SHA256MAJ: a=a, b=b, c=c
    uint64_t rs2_maj = ((uint64_t)c << 32) | (uint64_t)b;
    XCRY_SHA256MAJ(hw, (uint64_t)a, rs2_maj);
    check("sha256maj(a,b,c)", (uint32_t)hw, sha256maj_sw(a, b, c));

    // SHA256SIG0
    XCRY_SHA256SIG0(hw, (uint64_t)a);
    check("sha256sig0(0x12345678)", (uint32_t)hw, sha256sig0_sw(a));

    // SHA256SIG1
    XCRY_SHA256SIG1(hw, (uint64_t)a);
    check("sha256sig1(0x12345678)", (uint32_t)hw, sha256sig1_sw(a));

    printf("\n%d passed, %d failed\n", passed, failed);
    return failed;
}
