#include <stdint.h>

#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_FULL   (1u << 31)
#define AES_BASE    0x10040000UL
#define AES32(off)  (*(volatile uint32_t *)(AES_BASE + off))

void uart_putc(char c) { while(UART_TXDATA & UART_FULL); UART_TXDATA = c; }
void uart_puts(const char *s) { while(*s) uart_putc(*s++); }
void uart_putdec(uint64_t v) {
    if (v == 0) { uart_putc('0'); return; }
    char buf[20]; int i = 0;
    while (v > 0) { buf[i++] = '0' + (v % 10); v /= 10; }
    for (int j = i-1; j >= 0; j--) uart_putc(buf[j]);
}

static inline uint64_t rdcycle64() {
    uint64_t c;
    __asm__ volatile ("rdcycle %0" : "=r"(c));
    return c;
}

void delay() { for(volatile long d = 0; d < 5000000L; d++); }

int test(const char* nom,
         uint32_t k0, uint32_t k1, uint32_t k2, uint32_t k3,
         uint32_t d0, uint32_t d1, uint32_t d2, uint32_t d3,
         uint32_t e0, uint32_t e1, uint32_t e2, uint32_t e3) {

    // Medir con MMIO
    uint64_t tm0 = rdcycle64();
    AES32(0x00)=k0; AES32(0x04)=k1; AES32(0x08)=k2; AES32(0x0C)=k3;
    AES32(0x10)=d0; AES32(0x14)=d1; AES32(0x18)=d2; AES32(0x1C)=d3;
    AES32(0x20)=0x0; AES32(0x20)=0x1;
    volatile int t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint32_t o0=AES32(0x28), o1=AES32(0x2C),
             o2=AES32(0x30), o3=AES32(0x34);
    uint64_t cy_mmio = rdcycle64() - tm0;

    // Medir solo hardware
    AES32(0x00)=k0; AES32(0x04)=k1; AES32(0x08)=k2; AES32(0x0C)=k3;
    AES32(0x10)=d0; AES32(0x14)=d1; AES32(0x18)=d2; AES32(0x1C)=d3;
    AES32(0x20)=0x0;
    uint64_t t0 = rdcycle64();
    AES32(0x20)=0x1;
    t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint64_t cy_puro = rdcycle64() - t0;

    int pass = (o0==e0 && o1==e1 && o2==e2 && o3==e3);

    uart_puts(nom); uart_putc('\n');
    uart_puts("CY:"); uart_putdec(cy_puro); uart_putc('\n');
    uart_puts("CYM:"); uart_putdec(cy_mmio); uart_putc('\n');
    if(pass) uart_puts("PASS\n");
    else     uart_puts("FAIL\n");
    delay();

    return pass;
}

int main() {
    UART_TXCTRL = 1;

    int pass = 1;

    // V1 - FIPS-197 Apendice B
    pass &= test("V1",
        0x00010203,0x04050607,0x08090a0b,0x0c0d0e0f,
        0x00112233,0x44556677,0x8899aabb,0xccddeeff,
        0x69c4e0d8,0x6a7b0430,0xd8cdb780,0x70b4c55a);

    // V2 - NIST ECB Test 1
    pass &= test("V2",
        0x00000000,0x00000000,0x00000000,0x00000000,
        0xf34481ec,0x3cc627ba,0xcd5dc3fb,0x08f273e6,
        0x0336763e,0x966d9259,0x5a567cc9,0xce537f5e);

    // V3 - NIST ECB Test 2
    pass &= test("V3",
        0x00000000,0x00000000,0x00000000,0x00000000,
        0x9798c464,0x0bad75c7,0xc3227db9,0x10174e72,
        0xa9a1631b,0xf4996954,0xebc09395,0x7b234589);

    if(pass) uart_puts("ALL PASS\n");
    else     uart_puts("FAIL\n");

    return pass ? 0 : 1;
}
