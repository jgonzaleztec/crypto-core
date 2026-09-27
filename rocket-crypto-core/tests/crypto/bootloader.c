#include <stdint.h>

extern volatile uint64_t tohost;

#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_RXDATA (*(volatile uint32_t *)(0x10020004UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_RXCTRL (*(volatile uint32_t *)(0x1002000CUL))
#define UART_TXFULL  (1u << 31)
#define UART_RXEMPTY (1u << 31)
#define UART_TXEN    (1u << 0)
#define UART_RXEN    (1u << 0)

void uart_init() {
    UART_TXCTRL = UART_TXEN;
    UART_RXCTRL = UART_RXEN;
}

void uart_putc(char c) {
    while (UART_TXDATA & UART_TXFULL);
    UART_TXDATA = c;
}

uint8_t uart_getc() {
    uint32_t v;
    do { v = UART_RXDATA; } while (v & UART_RXEMPTY);
    return (uint8_t)(v & 0xFF);
}

int main() {
    uart_init();

    // Vaciar buffer UART por si llegaron bytes antes
    volatile int flush = 100000;
    while (flush-- > 0) {
        uint32_t v = UART_RXDATA;
        if (v & UART_RXEMPTY) break;
    }

    uart_putc('1');  // bootloader listo

    // Esperar sync 0xAA
    uint8_t b = uart_getc();
    if (b != 0xAA) {
        uart_putc('0');  // sync fallido
        tohost = 3;
        return 1;
    }
    uart_putc('1');  // sync recibido

    // Recibir tamanio
    uint32_t size = 0;
    size |= (uint32_t)uart_getc() << 0;
    size |= (uint32_t)uart_getc() << 8;
    size |= (uint32_t)uart_getc() << 16;
    size |= (uint32_t)uart_getc() << 24;

    // Recibir programa en 0x80010000
    uint8_t *dest = (uint8_t *)0x80010000UL;
    for (uint32_t i = 0; i < size; i++) {
        dest[i] = uart_getc();
    }
    uart_putc('1');  // programa recibido

    // Brincar al programa
    void (*entry)(void) = (void (*)(void))0x80010000UL;
    entry();

    tohost = 1;
    return 0;
}
