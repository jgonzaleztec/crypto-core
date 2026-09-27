#include <stdint.h>

#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_TXEN   (1u << 0)
#define UART_FULL   (1u << 31)

void uart_putc(char c) { while(UART_TXDATA & UART_FULL); UART_TXDATA = c; }
void uart_puts(const char *s) { while(*s) uart_putc(*s++); }

int main() {
    UART_TXCTRL = UART_TXEN;
    uart_puts("OK\n");
    return 0;
}
