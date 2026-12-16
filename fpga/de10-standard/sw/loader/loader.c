// ---------------------------------------------------------------------------
// loader.c -- UART loader for the DE10-Standard SoC (WP1a, docs/HSM_POC.md 6.2)
//
// Lives in the first 4 KB of RAM (sw/memory.ld) and is preloaded into the
// .sof. It receives a program over the SoC UART (the JTAG UART on the board,
// through rtl/uart_jtag_bridge.sv), checks it and jumps to it. The host side
// is host/load.py. A loaded program that returns comes back here (its crt0
// jumps to 0x8000_0000) and the loader waits for the next one.
//
// Protocol (little-endian; CRC-32 is the IEEE/zlib one):
//   host -> 'L' size(4) crc32(4)            image size and CRC of the image
//   loader  ACK ff ff | NAK ff ff           accepted | too large or empty
//   host -> 'F' seq(2) len(1) data crc32(4) data for offset seq*64, len <= 64;
//                                           the CRC covers seq, len and data
//   loader  ACK seq(2) | NAK seq(2)         stored | bad CRC or out of range
//   host -> 'G'                             run
//   loader  ACK fe fe | NAK fe fe           image CRC matches (jump) | not
// ACK = 0x06, NAK = 0x15. Frames are idempotent, so the host may resend any
// of them. A message whose bytes stop arriving for RX_TIMEOUT is dropped
// (the JTAG path can lose bytes on the host side). Other bytes are ignored.
// ---------------------------------------------------------------------------
#include <stdint.h>

#define F_CLK_HZ    35000000u
#define BAUD        115200u
#define RX_TIMEOUT  (F_CLK_HZ / 10)          // 100 ms, in cycles

#define UART        0x10020000UL
#define UART_TXDATA (*(volatile uint32_t *)(UART + 0x00))
#define UART_RXDATA (*(volatile uint32_t *)(UART + 0x04))
#define UART_TXCTRL (*(volatile uint32_t *)(UART + 0x08))
#define UART_RXCTRL (*(volatile uint32_t *)(UART + 0x0C))
#define UART_DIV    (*(volatile uint32_t *)(UART + 0x18))

#define ACK 0x06
#define NAK 0x15
#define FRAME_DATA 64
#define LOADER_RETURN_MAGIC 0x4c4f4144u      // "LOAD", see sw/payload/crt0.S

extern uint8_t _app_base[], _ram_end[];      // sw/loader/loader.ld

static uint32_t image_size, image_crc;

// GCC may turn copy loops into calls to these, even with -nostdlib.
void *memcpy(void *d, const void *s, unsigned long n) {
    uint8_t *dp = d;
    const uint8_t *sp = s;
    while (n--) *dp++ = *sp++;
    return d;
}

void *memset(void *d, int c, unsigned long n) {
    uint8_t *dp = d;
    while (n--) *dp++ = (uint8_t)c;
    return d;
}

static inline uint64_t cycles(void) {
    uint64_t c;
    __asm__ volatile("rdcycle %0" : "=r"(c));
    return c;
}

static void putc_(uint8_t c) {
    while (UART_TXDATA & 0x80000000u) { }
    UART_TXDATA = c;
}

static void puts_(const char *s) {
    while (*s) putc_((uint8_t)*s++);
}

static void putdec(uint32_t v) {
    char buf[11];
    int i = 10;
    buf[i] = 0;
    do { buf[--i] = (char)('0' + v % 10); v /= 10; } while (v);
    puts_(&buf[i]);
}

static void puthex(uint32_t v) {
    puts_("0x");
    for (int s = 28; s >= 0; s -= 4) putc_((uint8_t)"0123456789abcdef"[(v >> s) & 0xf]);
}

static int getc_blocking(void) {
    uint32_t v;
    do { v = UART_RXDATA; } while (v & 0x80000000u);
    return (int)(v & 0xff);
}

// One byte of a message, or -1 if none arrives within RX_TIMEOUT.
static int getc_timeout(void) {
    uint64_t t0 = cycles();
    do {
        uint32_t v = UART_RXDATA;
        if (!(v & 0x80000000u)) return (int)(v & 0xff);
    } while (cycles() - t0 < RX_TIMEOUT);
    return -1;
}

// Reads n bytes into buf; 0 on timeout.
static int get_bytes(uint8_t *buf, unsigned n) {
    for (unsigned i = 0; i < n; i++) {
        int c = getc_timeout();
        if (c < 0) return 0;
        buf[i] = (uint8_t)c;
    }
    return 1;
}

static uint32_t crc32_update(uint32_t crc, const uint8_t *p, uint32_t n) {
    crc = ~crc;
    while (n--) {
        crc ^= *p++;
        for (int k = 0; k < 8; k++) crc = (crc >> 1) ^ (0xedb88320u & -(crc & 1u));
    }
    return ~crc;
}

static uint32_t le32(const uint8_t *p) {
    return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}

static void reply(uint8_t code, uint16_t seq) {
    putc_(code);
    putc_((uint8_t)seq);
    putc_((uint8_t)(seq >> 8));
}

static void cmd_load(void) {
    uint8_t h[8];
    if (!get_bytes(h, sizeof h)) return;
    uint32_t size = le32(h);
    if (size == 0 || size > (uint32_t)(_ram_end - _app_base)) {
        image_size = 0;
        reply(NAK, 0xffff);
        return;
    }
    image_size = size;
    image_crc = le32(h + 4);
    reply(ACK, 0xffff);
}

static void cmd_frame(void) {
    uint8_t f[3 + FRAME_DATA + 4];
    if (!get_bytes(f, 3)) return;
    uint16_t seq = (uint16_t)(f[0] | f[1] << 8);
    unsigned len = f[2];
    if (len > FRAME_DATA) return;                 // corrupt header: let it time out
    if (!get_bytes(f + 3, len + 4)) return;
    uint32_t off = (uint32_t)seq * FRAME_DATA;
    if (crc32_update(0, f, 3 + len) != le32(f + 3 + len) ||
        image_size == 0 || off + len > image_size) {
        reply(NAK, seq);
        return;
    }
    for (unsigned i = 0; i < len; i++) _app_base[off + i] = f[3 + i];
    reply(ACK, seq);
}

static void cmd_go(void) {
    if (image_size == 0 || crc32_update(0, _app_base, image_size) != image_crc) {
        reply(NAK, 0xfefe);
        return;
    }
    reply(ACK, 0xfefe);
    __asm__ volatile("fence.i" ::: "memory");    // the program was written as data
    ((void (*)(void))_app_base)();
}

void loader_main(long code, unsigned long magic) {
    UART_DIV    = F_CLK_HZ / BAUD - 1;
    UART_TXCTRL = 1;
    UART_RXCTRL = 1;

    if ((uint32_t)magic == LOADER_RETURN_MAGIC) {
        puts_("\r\n[loader] program returned ");
        if ((int)code < 0) { putc_('-'); code = -code; }
        putdec((uint32_t)code);
    }
    puts_("\r\n[loader] ready: program at ");
    puthex((uint32_t)(uintptr_t)_app_base);
    puts_(", up to ");
    putdec((uint32_t)(_ram_end - _app_base) / 1024);
    puts_(" KB including its stack\r\n");

    for (;;) {
        switch (getc_blocking()) {
        case 'L': cmd_load();  break;
        case 'F': cmd_frame(); break;
        case 'G': cmd_go();    break;
        default:               break;          // stray byte: ignore
        }
    }
}
