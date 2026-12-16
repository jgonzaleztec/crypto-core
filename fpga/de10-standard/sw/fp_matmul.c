// fp_matmul.c -- floating point on the Rocket: multiplies two random 2x2
// matrices of doubles and prints A, B and C = A x B over the UART.
// Build and run: scripts/build-payload.sh sw/fp_matmul.c && host/load.py build/fp_matmul.elf
// Needs an SoC with an FPU (see "Programs for the loader" in README.md).
#include <stdint.h>

#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_TXEN   (1u << 0)
#define UART_FULL   (1u << 31)

static void uart_putc(char c) { while (UART_TXDATA & UART_FULL); UART_TXDATA = c; }
static void uart_puts(const char *s) { while (*s) uart_putc(*s++); }

static void put_uint(uint64_t v) {
    char buf[21];
    int i = 20;
    buf[i] = 0;
    do { buf[--i] = (char)('0' + v % 10); v /= 10; } while (v);
    uart_puts(&buf[i]);
}

// Prints x with 4 decimals (no printf without libc), right-aligned in 10 chars.
static void put_double(double x) {
    char buf[32];
    int n = 0;
    int neg = x < 0;
    if (neg) x = -x;
    uint64_t scaled = (uint64_t)(x * 10000.0 + 0.5);   // round to 4 decimals
    uint64_t ip = scaled / 10000, fp = scaled % 10000;
    for (int k = 0; k < 4; k++) { buf[n++] = (char)('0' + fp % 10); fp /= 10; }
    buf[n++] = '.';
    do { buf[n++] = (char)('0' + ip % 10); ip /= 10; } while (ip);
    if (neg) buf[n++] = '-';
    for (int pad = n; pad < 10; pad++) uart_putc(' ');
    while (n) uart_putc(buf[--n]);
}

// No hardware RNG: xorshift64, seeded from the cycle counter.
static uint64_t rng_state;
static uint64_t xorshift64(void) {
    uint64_t x = rng_state;
    x ^= x << 13; x ^= x >> 7; x ^= x << 17;
    return rng_state = x;
}
// Uniform double in [-10, 10)
static double rand_double(void) {
    return (double)(xorshift64() >> 11) * (1.0 / 9007199254740992.0) * 20.0 - 10.0;
}

static void print_matrix(const char *name, double m[2][2]) {
    uart_puts(name); uart_puts(" =\r\n");
    for (int i = 0; i < 2; i++) {
        uart_puts("  [");
        put_double(m[i][0]); uart_puts(" ");
        put_double(m[i][1]); uart_puts(" ]\r\n");
    }
}

int main(void) {
    UART_TXCTRL = UART_TXEN;
    uint64_t seed;
    __asm__ volatile("rdcycle %0" : "=r"(seed));
    rng_state = seed | 1;                               // xorshift needs a nonzero state

    double a[2][2], b[2][2], c[2][2];
    for (int i = 0; i < 2; i++)
        for (int j = 0; j < 2; j++) { a[i][j] = rand_double(); b[i][j] = rand_double(); }

    uint64_t t0, t1;
    __asm__ volatile("rdcycle %0" : "=r"(t0));
    for (int i = 0; i < 2; i++)
        for (int j = 0; j < 2; j++)
            c[i][j] = a[i][0] * b[0][j] + a[i][1] * b[1][j];
    __asm__ volatile("rdcycle %0" : "=r"(t1));

    uart_puts("\r\n2x2 matrix product in double precision (seed ");
    put_uint(seed); uart_puts(")\r\n");
    print_matrix("A", a);
    print_matrix("B", b);
    print_matrix("C = A x B", c);
    uart_puts("cycles: "); put_uint(t1 - t0); uart_puts("\r\n");
    return 0;
}
