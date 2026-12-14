// Operand hazards of the single-source xcry instructions.
//
// Each instruction reads rs1 from the register file while the instruction just
// before it reads a different register. If the decoder doesn't mark rs1 as read
// (rxs1), Rocket doesn't latch the operand and the instruction silently uses the
// previous instruction's rs1. That bug affected xcry.sha256sig0/sig1 and broke
// full SHA-256 digests while the isolated checks in xcry_misc.c passed.
#include "ci.h"

static uint32_t rotr(uint32_t x, int n) { return (x >> n) | (x << (32 - n)); }

// rs1 = a5, written several instructions earlier; the previous instruction (addi) reads
// the register holding `other` instead.
#define FAR_R1(op, f3, rd, x, other)                                     \
    __asm__ volatile ("mv a5, %1\n\t nop\n\t nop\n\t nop\n\t nop\n\t"   \
                      "addi a6, %2, 1\n\t"                               \
                      ".insn r " #op ", " #f3 ", 0x00, %0, a5, zero"     \
                      : "=&r"(rd) : "r"(x), "r"(other) : "a5", "a6")

int main(void) {
    ci_begin();
    const uint64_t other = 0xCAFEBABE;
    const uint32_t in[2] = {0x12345678, 0xDEADBEEF};
    for (int i = 0; i < 2; i++) {
        uint32_t x = in[i];
        uint64_t hw;
        FAR_R1(0x2b, 0x6, hw, (uint64_t)x, other);  // xcry.crc32
        uint32_t crc = x;
        for (int b = 0; b < 32; b++) crc = (crc & 1) ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
        CHECK(1, (uint32_t)hw == crc);
        FAR_R1(0x0b, 0x6, hw, (uint64_t)x, other);  // xcry.sha256s0
        CHECK(2, (uint32_t)hw == (rotr(x, 2) ^ rotr(x, 13) ^ rotr(x, 22)));
        FAR_R1(0x5b, 0x6, hw, (uint64_t)x, other);  // xcry.sha256s1
        CHECK(3, (uint32_t)hw == (rotr(x, 6) ^ rotr(x, 11) ^ rotr(x, 25)));
        FAR_R1(0x0b, 0x4, hw, (uint64_t)x, other);  // xcry.sha256sig0
        CHECK(4, (uint32_t)hw == (rotr(x, 7) ^ rotr(x, 18) ^ (x >> 3)));
        FAR_R1(0x5b, 0x4, hw, (uint64_t)x, other);  // xcry.sha256sig1
        CHECK(5, (uint32_t)hw == (rotr(x, 17) ^ rotr(x, 19) ^ (x >> 10)));
    }
    return ci_pass();
}
