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

    // V3 - NIST AES-128 clave diferente
    // key: ad7a2bd03eac835a6f620fdceb537a38
    // pt:  3ad77bb40d7a3660a89ecaf32466ef97
    // ct:  78db49d59faab79436feb0c5221025b9

    uint64_t tm0 = rdcycle64();
    AES32(0x00)=0xad7a2bd0; AES32(0x04)=0x3eac835a;
    AES32(0x08)=0x6f620fdc; AES32(0x0C)=0xeb537a38;
    AES32(0x10)=0x3ad77bb4; AES32(0x14)=0x0d7a3660;
    AES32(0x18)=0xa89ecaf3; AES32(0x1C)=0x2466ef97;
    AES32(0x20)=0x0; AES32(0x20)=0x1;
    volatile int t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint32_t o0=AES32(0x28), o1=AES32(0x2C),
             o2=AES32(0x30), o3=AES32(0x34);
    uint64_t cy_mmio = rdcycle64() - tm0;

    AES32(0x00)=0xad7a2bd0; AES32(0x04)=0x3eac835a;
    AES32(0x08)=0x6f620fdc; AES32(0x0C)=0xeb537a38;
    AES32(0x10)=0x3ad77bb4; AES32(0x14)=0x0d7a3660;
    AES32(0x18)=0xa89ecaf3; AES32(0x1C)=0x2466ef97;
    AES32(0x20)=0x0;
    uint64_t t0 = rdcycle64();
    AES32(0x20)=0x1;
    t = 10000000;
    while(!(AES32(0x24)&0x2) && t-->0);
    uint64_t cy_puro = rdcycle64() - t0;

    int pass = (o0==0x78db49d5 && o1==0x9faab794 &&
                o2==0x36feb0c5 && o3==0x221025b9);

    uart_puts("CY:"); uart_putdec(cy_puro); uart_putc('\n');
    uart_puts("CYM:"); uart_putdec(cy_mmio); uart_putc('\n');
    if(pass) uart_puts("PASS\n");
    else     uart_puts("FAIL\n");

    return pass ? 0 : 1;
}
