// AES-128 with the custom instructions (xcry.aes_ks1, xcry.aes_enc,
// xcry.aes_enclast): key expansion and encryption of three NIST vectors.
// Same algorithm as fw/benchmarks/aes_isa_v1.c, without the UART.
#include "ci.h"

#define XCRY_AES_ENC(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x7b, 0x7, 0x00, %0, %1, %2" : "=r"(rd) : "r"(rs1), "r"(rs2))
#define XCRY_AES_ENCLAST(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x2b, 0x4, 0x00, %0, %1, %2" : "=r"(rd) : "r"(rs1), "r"(rs2))
#define XCRY_AES_KS1(rd, rs1) \
    __asm__ volatile (".insn r 0x7b, 0x6, 0x00, %0, %1, zero" : "=r"(rd) : "r"(rs1))

static uint64_t rk_le(uint32_t w) {
    return ((uint64_t)(w & 0xff) << 24) | ((uint64_t)((w >> 8) & 0xff) << 16) |
           ((uint64_t)((w >> 16) & 0xff) << 8) | ((uint64_t)((w >> 24) & 0xff));
}

static void aes_key_expand(const uint8_t *key, uint32_t *rk) {
    for (int i = 0; i < 4; i++)
        rk[i] = ((uint32_t)key[i * 4] << 24) | ((uint32_t)key[i * 4 + 1] << 16) |
                ((uint32_t)key[i * 4 + 2] << 8) | key[i * 4 + 3];
    for (int i = 4; i < 44; i++) {
        if (i % 4 == 0) {
            uint64_t hw = 0;
            uint64_t rs1 = ((uint64_t)((i / 4) - 1) << 32) | (uint64_t)rk[i - 1];
            XCRY_AES_KS1(hw, rs1);
            rk[i] = rk[i - 4] ^ (uint32_t)hw;
        } else {
            rk[i] = rk[i - 4] ^ rk[i - 1];
        }
    }
}

static void aes_encrypt(const uint8_t *pt, const uint32_t *rk, uint8_t *ct) {
    uint64_t rs1 = 0, rs2 = 0;
    for (int i = 0; i < 8; i++) rs1 |= ((uint64_t)pt[i] << (i * 8));
    for (int i = 0; i < 8; i++) rs2 |= ((uint64_t)pt[8 + i] << (i * 8));
    rs1 ^= (rk_le(rk[1]) << 32) | rk_le(rk[0]);
    rs2 ^= (rk_le(rk[3]) << 32) | rk_le(rk[2]);
    for (int r = 0; r < 9; r++) {
        uint64_t hw1 = 0, hw2 = 0;
        XCRY_AES_ENC(hw1, rs1, rs2);
        XCRY_AES_ENC(hw2, rs2, rs1);
        rs1 = hw1 ^ ((rk_le(rk[(r + 1) * 4 + 1]) << 32) | rk_le(rk[(r + 1) * 4]));
        rs2 = hw2 ^ ((rk_le(rk[(r + 1) * 4 + 3]) << 32) | rk_le(rk[(r + 1) * 4 + 2]));
    }
    uint64_t hw1 = 0, hw2 = 0;
    XCRY_AES_ENCLAST(hw1, rs1, rs2);
    XCRY_AES_ENCLAST(hw2, rs2, rs1);
    uint64_t out1 = hw1 ^ ((rk_le(rk[41]) << 32) | rk_le(rk[40]));
    uint64_t out2 = hw2 ^ ((rk_le(rk[43]) << 32) | rk_le(rk[42]));
    for (int i = 0; i < 8; i++) ct[i] = (out1 >> (i * 8)) & 0xff;
    for (int i = 0; i < 8; i++) ct[8 + i] = (out2 >> (i * 8)) & 0xff;
}

struct vec { uint8_t key[16], pt[16], ct[16]; };

static const struct vec V[3] = {
    {  // V1: FIPS-197 Appendix B
        {0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f},
        {0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff},
        {0x69, 0xc4, 0xe0, 0xd8, 0x6a, 0x7b, 0x04, 0x30, 0xd8, 0xcd, 0xb7, 0x80, 0x70, 0xb4, 0xc5, 0x5a},
    },
    {  // V2: NIST ECB test 1
        {0},
        {0xf3, 0x44, 0x81, 0xec, 0x3c, 0xc6, 0x27, 0xba, 0xcd, 0x5d, 0xc3, 0xfb, 0x08, 0xf2, 0x73, 0xe6},
        {0x03, 0x36, 0x76, 0x3e, 0x96, 0x6d, 0x92, 0x59, 0x5a, 0x56, 0x7c, 0xc9, 0xce, 0x53, 0x7f, 0x5e},
    },
    {  // V3: NIST ECB test 2
        {0xad, 0x7a, 0x2b, 0xd0, 0x3e, 0xac, 0x83, 0x5a, 0x6f, 0x62, 0x0f, 0xdc, 0xeb, 0x53, 0x7a, 0x38},
        {0x3a, 0xd7, 0x7b, 0xb4, 0x0d, 0x7a, 0x36, 0x60, 0xa8, 0x9e, 0xca, 0xf3, 0x24, 0x66, 0xef, 0x97},
        {0x78, 0xdb, 0x49, 0xd5, 0x9f, 0xaa, 0xb7, 0x94, 0x36, 0xfe, 0xb0, 0xc5, 0x22, 0x10, 0x25, 0xb9},
    },
};

int main(void) {
    ci_begin();
    for (int v = 0; v < 3; v++) {
        uint32_t rk[44];
        uint8_t ct[16];
        aes_key_expand(V[v].key, rk);
        aes_encrypt(V[v].pt, rk, ct);
        for (int i = 0; i < 16; i++)
            CHECK(v + 1, ct[i] == V[v].ct[i]);  // 1, 2, 3: wrong ciphertext for V1, V2, V3
    }
    return ci_pass();
}
