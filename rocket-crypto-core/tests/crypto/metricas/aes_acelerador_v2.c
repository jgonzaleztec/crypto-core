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

int main() {
    UART_TXCTRL = 1;

    // V2 - NIST ECB Test 1
    // key: 00000000000000000000000000000000
    // pt:  f34481ec3cc627bacd5dc3fb08f273e6
    // ct:  0336763e966d92595a567cc9ce537f5e

    uint64_t tm0 = rdcycle64();
    AES32(0x00)=0x00000000; AES32(0x04)=0x00000000;
    AES32(0x08)=0x00000000; AES32(0x0C)=0x00000000;
    AES32(0x10)=0xf34481ec; AES32(0x14)=0x3cc627ba;
    AES32(0x18)=0xcd5dc3fb; AES32(0x1C)=0x08f273e6;
    AES32(0x20)=0x0; AES32(0x20)=0x1;
    volatile int t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint32_t o0=AES32(0x28), o1=AES32(0x2C),
             o2=AES32(0x30), o3=AES32(0x34);
    uint64_t cy_mmio = rdcycle64() - tm0;

    AES32(0x00)=0x00000000; AES32(0x04)=0x00000000;
    AES32(0x08)=0x00000000; AES32(0x0C)=0x00000000;
    AES32(0x10)=0xf34481ec; AES32(0x14)=0x3cc627ba;
    AES32(0x18)=0xcd5dc3fb; AES32(0x1C)=0x08f273e6;
    AES32(0x20)=0x0;
    uint64_t t0 = rdcycle64();
    AES32(0x20)=0x1;
    t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint64_t cy_puro = rdcycle64() - t0;

    int pass = (o0==0x0336763e && o1==0x966d9259 &&
                o2==0x5a567cc9 && o3==0xce537f5e);

    uart_puts("CY:"); uart_putdec(cy_puro); uart_putc('\n');
    uart_puts("CYM:"); uart_putdec(cy_mmio); uart_putc('\n');
    if(pass) uart_puts("PASS\n");
    else     uart_puts("FAIL\n");

    return pass ? 0 : 1;
}
