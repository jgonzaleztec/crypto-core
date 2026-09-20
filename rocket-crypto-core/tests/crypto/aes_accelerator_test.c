#include <stdint.h>

#define AES_BASE    0x10040000UL
#define AES32(off)  (*(volatile uint32_t *)(AES_BASE + off))
#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_FULL   (1u << 31)

void uart_putc(char c) { while(UART_TXDATA & UART_FULL); UART_TXDATA = c; }
void uart_puts(const char *s) { while(*s) uart_putc(*s++); }
void uart_puthex(uint32_t v) {
    const char h[] = "0123456789abcdef";
    for(int i = 28; i >= 0; i -= 4) uart_putc(h[(v >> i) & 0xF]);
}

int main() {
    UART_TXCTRL = 1;

    // Vector NIST FIPS 197
    AES32(0x00) = 0x00010203; AES32(0x04) = 0x04050607;
    AES32(0x08) = 0x08090a0b; AES32(0x0C) = 0x0c0d0e0f;
    AES32(0x10) = 0x00112233; AES32(0x14) = 0x44556677;
    AES32(0x18) = 0x8899aabb; AES32(0x1C) = 0xccddeeff;
    AES32(0x20) = 0x1;

    volatile int t = 10000000;
    while (!(AES32(0x24) & 0x2) && t-- > 0);

    uint32_t o0 = AES32(0x28); uint32_t o1 = AES32(0x2C);
    uint32_t o2 = AES32(0x30); uint32_t o3 = AES32(0x34);

    int pass = (o0==0x69c4e0d8 && o1==0x6a7b0430 &&
                o2==0xd8cdb780 && o3==0x70b4c55a);

    if (pass) uart_puts("PASS\n");
    else uart_puts("FAIL\n");

    uart_puts("hw:");
    uart_puthex(o0); uart_puthex(o1);
    uart_puthex(o2); uart_puthex(o3);
    uart_putc('\n');
    uart_puts("exp:69c4e0d86a7b0430d8cdb78070b4c55a\n");

    // return 0 = PASS, return 1 = FAIL
    // startup.S maneja el tohost
    return pass ? 0 : 1;
}
