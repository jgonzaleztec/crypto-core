// AES-128 accelerator over AXI4-Lite (0x10040000): encrypts three NIST vectors
// and checks that it signals done and that the ciphertext matches.
// Register map: docs/ARCHITECTURE.md (same accesses as fw/benchmarks/aes_acelerador_v2.c).
#include "ci.h"

#define AES_BASE   0x10040000UL
#define AES32(off) (*(volatile uint32_t *)(AES_BASE + (off)))

struct vec { uint32_t k[4], pt[4], ct[4]; };

static const struct vec V[3] = {
    // V1: FIPS-197 Appendix B
    {{0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f},
     {0x00112233, 0x44556677, 0x8899aabb, 0xccddeeff},
     {0x69c4e0d8, 0x6a7b0430, 0xd8cdb780, 0x70b4c55a}},
    // V2: NIST ECB test 1
    {{0, 0, 0, 0},
     {0xf34481ec, 0x3cc627ba, 0xcd5dc3fb, 0x08f273e6},
     {0x0336763e, 0x966d9259, 0x5a567cc9, 0xce537f5e}},
    // V3: NIST ECB test 2
    {{0xad7a2bd0, 0x3eac835a, 0x6f620fdc, 0xeb537a38},
     {0x3ad77bb4, 0x0d7a3660, 0xa89ecaf3, 0x2466ef97},
     {0x78db49d5, 0x9faab794, 0x36feb0c5, 0x221025b9}},
};

int main(void) {
    ci_begin();
    for (int i = 0; i < 3; i++) {
        const struct vec *v = &V[i];
        for (int w = 0; w < 4; w++) AES32(0x00 + 4 * w) = v->k[w];
        for (int w = 0; w < 4; w++) AES32(0x10 + 4 * w) = v->pt[w];
        AES32(0x20) = 0x0;
        AES32(0x20) = 0x1;  // start

        volatile int t = 100000;
        while (!(AES32(0x24) & 0x2) && t > 0) t--;
        CHECK(10 * (i + 1) + 1, t > 0);  // 11, 21, 31: done bit never set

        for (int w = 0; w < 4; w++)
            CHECK(10 * (i + 1) + 2, AES32(0x28 + 4 * w) == v->ct[w]);  // 12, 22, 32: wrong ciphertext
    }
    return ci_pass();
}
