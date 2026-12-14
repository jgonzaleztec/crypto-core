// SHA-256 digests computed with the custom instructions (xcry.sha256s0/s1/ch/
// maj/sig0/sig1), checked against the FIPS 180-2 test vectors: the empty
// message, "abc" (one block) and a 56-byte message (two blocks after padding).
// Compression follows fw/isa-pk/sha256_full_test.c, extended to several blocks.
#include "ci.h"

#define INSN_R1(op, f3, rd, rs1) \
    __asm__ volatile (".insn r " #op ", " #f3 ", 0x00, %0, %1, zero" : "=r"(rd) : "r"(rs1))
#define INSN_R2(op, f3, rd, rs1, rs2) \
    __asm__ volatile (".insn r " #op ", " #f3 ", 0x00, %0, %1, %2" : "=r"(rd) : "r"(rs1), "r"(rs2))

static const uint32_t K[64] = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
};

static void compress(uint32_t h[8], const uint8_t block[64]) {
    uint32_t W[64];
    for (int i = 0; i < 16; i++)
        W[i] = ((uint32_t)block[i * 4] << 24) | ((uint32_t)block[i * 4 + 1] << 16) |
               ((uint32_t)block[i * 4 + 2] << 8) | block[i * 4 + 3];
    for (int i = 16; i < 64; i++) {
        uint64_t sig0, sig1;
        INSN_R1(0x5b, 0x4, sig1, (uint64_t)W[i - 2]);   // xcry.sha256sig1
        INSN_R1(0x0b, 0x4, sig0, (uint64_t)W[i - 15]);  // xcry.sha256sig0
        W[i] = (uint32_t)sig1 + W[i - 7] + (uint32_t)sig0 + W[i - 16];
    }
    uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7];
    for (int i = 0; i < 64; i++) {
        uint64_t s0, s1, ch, maj;
        INSN_R1(0x5b, 0x6, s1, (uint64_t)e);                            // xcry.sha256s1
        INSN_R2(0x0b, 0x7, ch, (uint64_t)e, ((uint64_t)g << 32) | f);   // xcry.sha256ch
        uint32_t t1 = hh + (uint32_t)s1 + (uint32_t)ch + K[i] + W[i];
        INSN_R1(0x0b, 0x6, s0, (uint64_t)a);                            // xcry.sha256s0
        INSN_R2(0x5b, 0x7, maj, (uint64_t)a, ((uint64_t)c << 32) | b);  // xcry.sha256maj
        uint32_t t2 = (uint32_t)s0 + (uint32_t)maj;
        hh = g; g = f; f = e; e = d + t1;
        d = c; c = b; b = a; a = t1 + t2;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += d;
    h[4] += e; h[5] += f; h[6] += g; h[7] += hh;
}

// Messages up to 119 bytes (at most two blocks after padding).
static void sha256(const uint8_t *msg, uint32_t len, uint32_t h[8]) {
    static const uint32_t H0[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
                                   0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
    uint8_t buf[128];
    uint32_t nblocks = (len + 9 + 63) / 64;
    for (int i = 0; i < 8; i++) h[i] = H0[i];
    for (uint32_t i = 0; i < 64 * nblocks; i++) buf[i] = i < len ? msg[i] : 0;
    buf[len] = 0x80;
    uint64_t bits = (uint64_t)len * 8;
    for (int i = 0; i < 8; i++) buf[64 * nblocks - 1 - i] = (bits >> (8 * i)) & 0xff;
    for (uint32_t blk = 0; blk < nblocks; blk++) compress(h, buf + 64 * blk);
}

struct vec { const char *msg; uint32_t digest[8]; };

static const struct vec V[3] = {
    {"", {0xe3b0c442, 0x98fc1c14, 0x9afbf4c8, 0x996fb924,
          0x27ae41e4, 0x649b934c, 0xa495991b, 0x7852b855}},
    {"abc", {0xba7816bf, 0x8f01cfea, 0x414140de, 0x5dae2223,
             0xb00361a3, 0x96177a9c, 0xb410ff61, 0xf20015ad}},
    {"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq",
     {0x248d6a61, 0xd20638b8, 0xe5c02693, 0x0c3e6039,
      0xa33ce459, 0x64ff2167, 0xf6ecedd4, 0x19db06c1}},
};

int main(void) {
    ci_begin();
    for (int v = 0; v < 3; v++) {
        uint32_t len = 0, h[8];
        while (V[v].msg[len]) len++;
        sha256((const uint8_t *)V[v].msg, len, h);
        for (int i = 0; i < 8; i++)
            CHECK(v + 1, h[i] == V[v].digest[i]);  // 1, 2, 3: wrong digest for "", "abc", 56 bytes
    }
    return ci_pass();
}
