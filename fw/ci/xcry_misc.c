// The non-AES custom instructions: xcry.crc32, xcry.clmul and the six SHA-256
// helpers, each compared with a software reference on a few inputs.
// Encodings and references come from fw/isa-pk/*_test.c.
#include "ci.h"

#define INSN_R1(op, f3, rd, rs1) \
    __asm__ volatile (".insn r " #op ", " #f3 ", 0x00, %0, %1, zero" : "=r"(rd) : "r"(rs1))
#define INSN_R2(op, f3, rd, rs1, rs2) \
    __asm__ volatile (".insn r " #op ", " #f3 ", 0x00, %0, %1, %2" : "=r"(rd) : "r"(rs1), "r"(rs2))

static uint32_t rotr(uint32_t x, int n) { return (x >> n) | (x << (32 - n)); }

static uint32_t crc32_sw(uint32_t crc) {
    for (int i = 0; i < 32; i++) crc = (crc & 1) ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    return crc;
}

static uint64_t clmul_sw(uint32_t a, uint32_t b) {
    uint64_t r = 0;
    for (int i = 0; i < 32; i++)
        if ((b >> i) & 1) r ^= (uint64_t)a << i;
    return r;
}

static const uint32_t IN[4] = {0x12345678, 0xDEADBEEF, 0x00000001, 0xFFFFFFFF};

int main(void) {
    ci_begin();
    for (int i = 0; i < 4; i++) {
        uint32_t a = IN[i], b = IN[(i + 1) % 4], c = IN[(i + 2) % 4];
        uint64_t hw;

        INSN_R1(0x2b, 0x6, hw, (uint64_t)a);                                   // xcry.crc32
        CHECK(1, (uint32_t)hw == crc32_sw(a));
        INSN_R2(0x2b, 0x7, hw, (uint64_t)a, (uint64_t)b);                      // xcry.clmul
        CHECK(2, hw == clmul_sw(a, b));
        INSN_R1(0x0b, 0x6, hw, (uint64_t)a);                                   // xcry.sha256s0
        CHECK(3, (uint32_t)hw == (rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)));
        INSN_R1(0x5b, 0x6, hw, (uint64_t)a);                                   // xcry.sha256s1
        CHECK(4, (uint32_t)hw == (rotr(a, 6) ^ rotr(a, 11) ^ rotr(a, 25)));
        INSN_R2(0x0b, 0x7, hw, (uint64_t)a, ((uint64_t)c << 32) | b);          // xcry.sha256ch
        CHECK(5, (uint32_t)hw == ((a & b) ^ (~a & c)));
        INSN_R2(0x5b, 0x7, hw, (uint64_t)a, ((uint64_t)c << 32) | b);          // xcry.sha256maj
        CHECK(6, (uint32_t)hw == ((a & b) ^ (a & c) ^ (b & c)));
        INSN_R1(0x0b, 0x4, hw, (uint64_t)a);                                   // xcry.sha256sig0
        CHECK(7, (uint32_t)hw == (rotr(a, 7) ^ rotr(a, 18) ^ (a >> 3)));
        INSN_R1(0x5b, 0x4, hw, (uint64_t)a);                                   // xcry.sha256sig1
        CHECK(8, (uint32_t)hw == (rotr(a, 17) ^ rotr(a, 19) ^ (a >> 10)));
    }
    return ci_pass();
}
