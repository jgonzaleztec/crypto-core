// ---------------------------------------------------------------------------
// main.c -- AES-128 accelerator test on the DE10-Standard (Nios V/m, JTAG UART)
//
// 1. Known-answer tests: FIPS-197 Appendix B and C.1, all-zero key/block.
// 2. N_RANDOM random key/plaintext pairs, accelerator vs. software AES-128.
// 3. Cycle counts (35 MHz clock, counter in aes_avalon.sv):
//      CY  = start write -> data_ready seen by the CPU
//      CYM = full MMIO sequence: write key + data, start, poll, read output
//      SW  = software AES-128 on the Nios V/m (RV32I, no multiplier)
// Prints PASS/FAIL. LEDR: 0x00F while running, 0x3FF on PASS, 0x2AA on FAIL.
// Read with:  juart-terminal -c 1 -d 2 -i 0
// ---------------------------------------------------------------------------
#include <stdint.h>

#define LED_DATA   (*(volatile uint32_t *)0x10020100u)
#define JUART_DATA (*(volatile uint32_t *)0x10020040u)
#define JUART_CTRL (*(volatile uint32_t *)0x10020044u)

#define AES        0x10000000u
#define AES_KEY(i) (*(volatile uint32_t *)(AES + 0x00 + 4 * (i)))
#define AES_DIN(i) (*(volatile uint32_t *)(AES + 0x10 + 4 * (i)))
#define AES_CTRL   (*(volatile uint32_t *)(AES + 0x20))
#define AES_STAT   (*(volatile uint32_t *)(AES + 0x24))
#define AES_OUT(i) (*(volatile uint32_t *)(AES + 0x28 + 4 * (i)))
#define CYCLE_LO   (*(volatile uint32_t *)(AES + 0x80))
#define CYCLE_HI   (*(volatile uint32_t *)(AES + 0x84))

#define N_RANDOM 1000u

// ----------------------------- JTAG UART ------------------------------------
static void putch(char c) {
    while ((JUART_CTRL >> 16) == 0) { }   // wait for TX FIFO space
    JUART_DATA = (uint8_t)c;
}
static void puts_(const char *s) { while (*s) putch(*s++); }
static void puthex32(uint32_t v) {
    for (int i = 28; i >= 0; i -= 4) putch("0123456789abcdef"[(v >> i) & 0xF]);
}
static void putdec(uint32_t v) {
    char b[11]; int n = 0;
    do { uint32_t q = 0, r = v;               // divide by 10 without a divider
         while (r >= 10) { r -= 10; q++; }    // (fine for small values)
         b[n++] = (char)('0' + r); v = q; } while (v);
    while (n) putch(b[--n]);
}
static void putblk(const uint32_t w[4]) { for (int i = 0; i < 4; i++) puthex32(w[i]); }

// ----------------------------- cycle counter --------------------------------
static inline uint32_t cycles(void) { return CYCLE_LO; }   // low word suffices

// ----------------------------- accelerator ----------------------------------
// Words are big-endian as in FIPS-197: w[0] holds bytes 0..3 of the block.
static uint32_t last_cy;
static void aes_hw(const uint32_t key[4], const uint32_t pt[4], uint32_t ct[4]) {
    for (int i = 0; i < 4; i++) AES_KEY(i) = key[i];
    for (int i = 0; i < 4; i++) AES_DIN(i) = pt[i];
    AES_CTRL = 0;                              // start acts on bit 0
    uint32_t t0 = cycles();
    AES_CTRL = 1;
    while ((AES_STAT & 2u) == 0) { }
    last_cy = cycles() - t0;
    for (int i = 0; i < 4; i++) ct[i] = AES_OUT(i);
}

// ----------------------------- software AES-128 -----------------------------
static uint8_t sbox[256];
static void sbox_init(void) {                  // generated: no 256-byte table to type
    uint8_t p = 1, q = 1;
    do {
        p = p ^ (uint8_t)(p << 1) ^ (p & 0x80 ? 0x1B : 0);
        q ^= q << 1; q ^= q << 2; q ^= q << 4; if (q & 0x80) q ^= 0x09;
        uint8_t x = q ^ (uint8_t)((q << 1) | (q >> 7)) ^ (uint8_t)((q << 2) | (q >> 6))
                      ^ (uint8_t)((q << 3) | (q >> 5)) ^ (uint8_t)((q << 4) | (q >> 4));
        sbox[p] = x ^ 0x63;
    } while (p != 1);
    sbox[0] = 0x63;
}
static uint8_t xt(uint8_t a) { return (uint8_t)(a << 1) ^ (a & 0x80 ? 0x1B : 0); }

static void aes_sw(const uint32_t key[4], const uint32_t pt[4], uint32_t ct[4]) {
    uint8_t s[16], rk[16];
    for (int i = 0; i < 16; i++) {
        s[i]  = (uint8_t)(pt[i >> 2]  >> (24 - 8 * (i & 3)));
        rk[i] = (uint8_t)(key[i >> 2] >> (24 - 8 * (i & 3)));
    }
    uint8_t rcon = 1;
    for (int i = 0; i < 16; i++) s[i] ^= rk[i];
    for (int r = 1; r <= 10; r++) {
        uint8_t t[16];
        for (int i = 0; i < 16; i++) t[i] = sbox[s[(i + 4 * (i & 3)) & 15]];  // SubBytes+ShiftRows
        if (r != 10)
            for (int c = 0; c < 4; c++) {                                     // MixColumns
                uint8_t *a = &t[4 * c], a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
                uint8_t e = a0 ^ a1 ^ a2 ^ a3;
                a[0] ^= e ^ xt(a0 ^ a1); a[1] ^= e ^ xt(a1 ^ a2);
                a[2] ^= e ^ xt(a2 ^ a3); a[3] ^= e ^ xt(a3 ^ a0);
            }
        // next round key
        rk[0] ^= sbox[rk[13]] ^ rcon; rk[1] ^= sbox[rk[14]];
        rk[2] ^= sbox[rk[15]];        rk[3] ^= sbox[rk[12]];
        for (int i = 4; i < 16; i++) rk[i] ^= rk[i - 4];
        rcon = xt(rcon);
        for (int i = 0; i < 16; i++) s[i] = t[i] ^ rk[i];
    }
    for (int w = 0; w < 4; w++)
        ct[w] = (uint32_t)s[4 * w] << 24 | (uint32_t)s[4 * w + 1] << 16 |
                (uint32_t)s[4 * w + 2] << 8 | s[4 * w + 3];
}

// ----------------------------- tests ----------------------------------------
static uint32_t rng = 0x2545F491u;
static uint32_t xorshift(void) { rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5; return rng; }
static int eq(const uint32_t a[4], const uint32_t b[4]) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

struct kat { const char *name; uint32_t key[4], pt[4], ct[4]; };
static const struct kat kats[] = {
    { "FIPS-197 C.1",
      {0x00010203, 0x04050607, 0x08090a0b, 0x0c0d0e0f},
      {0x00112233, 0x44556677, 0x8899aabb, 0xccddeeff},
      {0x69c4e0d8, 0x6a7b0430, 0xd8cdb780, 0x70b4c55a} },
    { "FIPS-197 B  ",
      {0x2b7e1516, 0x28aed2a6, 0xabf71588, 0x09cf4f3c},
      {0x3243f6a8, 0x885a308d, 0x313198a2, 0xe0370734},
      {0x3925841d, 0x02dc09fb, 0xdc118597, 0x196a0b32} },
    { "zero key/pt ",
      {0, 0, 0, 0}, {0, 0, 0, 0},
      {0x66e94bd4, 0xef8a2c3b, 0x884cfa59, 0xca342b2e} },
};

int main(void) {
    int fails = 0;
    uint32_t ct[4], ref[4];
    LED_DATA = 0x0F;
    sbox_init();
    puts_("\r\n=== AES-128 accelerator test, DE10-Standard (Nios V/m @ 35 MHz) ===\r\n");

    for (unsigned k = 0; k < sizeof kats / sizeof kats[0]; k++) {
        aes_hw(kats[k].key, kats[k].pt, ct);
        aes_sw(kats[k].key, kats[k].pt, ref);
        int ok = eq(ct, kats[k].ct) && eq(ref, kats[k].ct);
        fails += !ok;
        puts_(kats[k].name); puts_(" hw="); putblk(ct);
        puts_(ok ? " OK" : " FAIL");
        if (!eq(ref, kats[k].ct)) puts_(" (software reference wrong)");
        puts_(" CY="); putdec(last_cy); puts_("\r\n");
    }

    unsigned rfails = 0;
    for (unsigned n = 0; n < N_RANDOM; n++) {
        uint32_t key[4], pt[4];
        for (int i = 0; i < 4; i++) { key[i] = xorshift(); pt[i] = xorshift(); }
        aes_hw(key, pt, ct);
        aes_sw(key, pt, ref);
        if (!eq(ct, ref)) {
            if (rfails < 4) {
                puts_("random mismatch key="); putblk(key); puts_(" pt="); putblk(pt);
                puts_(" hw="); putblk(ct); puts_(" sw="); putblk(ref); puts_("\r\n");
            }
            rfails++;
        }
    }
    fails += rfails != 0;
    puts_("random vectors: "); putdec(N_RANDOM - rfails); puts_("/"); putdec(N_RANDOM);
    puts_(" match\r\n");

    // timing with the FIPS-197 C.1 vector
    uint32_t t0 = cycles();
    aes_hw(kats[0].key, kats[0].pt, ct);
    uint32_t cym = cycles() - t0;
    t0 = cycles();
    aes_sw(kats[0].key, kats[0].pt, ref);
    uint32_t sw = cycles() - t0;
    puts_("cycles: CY="); putdec(last_cy); puts_(" CYM="); putdec(cym);
    puts_(" SW="); putdec(sw); puts_("\r\n");

    puts_(fails ? "RESULT: FAIL\r\n" : "RESULT: PASS\r\n");
    LED_DATA = fails ? 0x2AAu : 0x3FFu;
    for (;;) { }
}
