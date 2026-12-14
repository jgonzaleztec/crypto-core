#include <stdint.h>

#define UART_TXDATA (*(volatile uint32_t *)(0x10020000UL))
#define UART_TXCTRL (*(volatile uint32_t *)(0x10020008UL))
#define UART_FULL   (1u << 31)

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

#define XCRY_AES_ENC(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x7b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))
#define XCRY_AES_ENCLAST(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x2b, 0x4, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))
#define XCRY_AES_KS1(rd, rs1) \
    __asm__ volatile (".insn r 0x7b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

static uint64_t rk_le(uint32_t w) {
    return ((uint64_t)(w&0xff)<<24)|((uint64_t)((w>>8)&0xff)<<16)|
           ((uint64_t)((w>>16)&0xff)<<8)|((uint64_t)((w>>24)&0xff));
}

void aes_key_expand(const uint8_t *key, uint32_t *rk) {
    for(int i=0;i<4;i++)
        rk[i]=((uint32_t)key[i*4]<<24)|((uint32_t)key[i*4+1]<<16)|
               ((uint32_t)key[i*4+2]<<8)|key[i*4+3];
    for(int i=4;i<44;i++) {
        if(i%4==0) {
            uint64_t hw=0;
            uint64_t rs1=((uint64_t)((i/4)-1)<<32)|(uint64_t)rk[i-1];
            XCRY_AES_KS1(hw, rs1);
            rk[i]=rk[i-4]^(uint32_t)hw;
        } else { rk[i]=rk[i-4]^rk[i-1]; }
    }
}

void aes_encrypt(const uint8_t *pt, const uint32_t *rk, uint8_t *ct) {
    uint64_t rs1=0, rs2=0;
    for(int i=0;i<8;i++) rs1|=((uint64_t)pt[i]<<(i*8));
    for(int i=0;i<8;i++) rs2|=((uint64_t)pt[8+i]<<(i*8));
    rs1^=(rk_le(rk[1])<<32)|rk_le(rk[0]);
    rs2^=(rk_le(rk[3])<<32)|rk_le(rk[2]);
    for(int r=0;r<9;r++) {
        uint64_t hw1=0, hw2=0;
        XCRY_AES_ENC(hw1, rs1, rs2);
        XCRY_AES_ENC(hw2, rs2, rs1);
        rs1=hw1^((rk_le(rk[(r+1)*4+1])<<32)|rk_le(rk[(r+1)*4]));
        rs2=hw2^((rk_le(rk[(r+1)*4+3])<<32)|rk_le(rk[(r+1)*4+2]));
    }
    uint64_t hw1=0, hw2=0;
    XCRY_AES_ENCLAST(hw1, rs1, rs2);
    XCRY_AES_ENCLAST(hw2, rs2, rs1);
    uint64_t out1=hw1^((rk_le(rk[41])<<32)|rk_le(rk[40]));
    uint64_t out2=hw2^((rk_le(rk[43])<<32)|rk_le(rk[42]));
    for(int i=0;i<8;i++) ct[i]=(out1>>(i*8))&0xff;
    for(int i=0;i<8;i++) ct[8+i]=(out2>>(i*8))&0xff;
}

int main() {
    UART_TXCTRL = 1;

    // V3 - NIST AES-128 clave diferente
    uint8_t key[16]={0xad,0x7a,0x2b,0xd0,0x3e,0xac,0x83,0x5a,
                     0x6f,0x62,0x0f,0xdc,0xeb,0x53,0x7a,0x38};
    uint8_t pt[16]= {0x3a,0xd7,0x7b,0xb4,0x0d,0x7a,0x36,0x60,
                     0xa8,0x9e,0xca,0xf3,0x24,0x66,0xef,0x97};
    uint8_t exp[16]={0x78,0xdb,0x49,0xd5,0x9f,0xaa,0xb7,0x94,
                     0x36,0xfe,0xb0,0xc5,0x22,0x10,0x25,0xb9};

    uint32_t rk[44];
    uint8_t ct[16]={0};

    aes_key_expand(key, rk);
    uint64_t t0 = rdcycle64();
    aes_encrypt(pt, rk, ct);
    uint64_t cy = rdcycle64() - t0;

    int pass = 1;
    for(int i=0;i<16;i++) if(ct[i]!=exp[i]){pass=0;break;}

    uart_puts("CY:"); uart_putdec(cy); uart_putc('\n');
    if(pass) uart_puts("PASS\n");
    else     uart_puts("FAIL\n");

    return pass ? 0 : 1;
}
