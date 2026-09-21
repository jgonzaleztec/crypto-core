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

// ── ISA ───────────────────────────────────────────────────────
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
        } else {
            rk[i]=rk[i-4]^rk[i-1];
        }
    }
}

void aes_isa(const uint8_t *pt, const uint32_t *rk, uint8_t *ct) {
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

// ── Acelerador HW ─────────────────────────────────────────────
#define AES_BASE    0x10040000UL
#define AES32(off)  (*(volatile uint32_t *)(AES_BASE + off))

uint32_t hw_o0, hw_o1, hw_o2, hw_o3;

void aes_hw(uint32_t k0, uint32_t k1, uint32_t k2, uint32_t k3,
            uint32_t d0, uint32_t d1, uint32_t d2, uint32_t d3) {
    AES32(0x00)=k0; AES32(0x04)=k1; AES32(0x08)=k2; AES32(0x0C)=k3;
    AES32(0x10)=d0; AES32(0x14)=d1; AES32(0x18)=d2; AES32(0x1C)=d3;
    AES32(0x20) = 0x0;
    AES32(0x20) = 0x1;
    volatile int t = 10000000;
    while (!(AES32(0x24) & 0x2) && t-- > 0);
    hw_o0=AES32(0x28); hw_o1=AES32(0x2C);
    hw_o2=AES32(0x30); hw_o3=AES32(0x34);
}

// ── Test ──────────────────────────────────────────────────────
int run_test(const char* nom,
             const uint8_t* pt, const uint8_t* exp_bytes,
             uint32_t d0, uint32_t d1, uint32_t d2, uint32_t d3,
             uint32_t e0, uint32_t e1, uint32_t e2, uint32_t e3,
             const uint32_t* rk,
             uint32_t k0, uint32_t k1, uint32_t k2, uint32_t k3) {

    uart_puts(nom); uart_putc('\n');

    // ISA
    uint8_t ct[16]={0};
    uint64_t t0 = rdcycle64();
    aes_isa(pt, rk, ct);
    uint64_t isa_cy = rdcycle64() - t0;

    int isa_pass = 1;
    for(int i=0;i<16;i++) if(ct[i]!=exp_bytes[i]){isa_pass=0;break;}
    uart_puts("ALU: ");
    if(isa_pass) uart_puts("PASS "); else uart_puts("FAIL ");
    uart_putdec(isa_cy); uart_puts(" cy\n");

    // HW
    t0 = rdcycle64();
    aes_hw(k0,k1,k2,k3,d0,d1,d2,d3);
    uint64_t hw_cy = rdcycle64() - t0;

    int hw_pass = (hw_o0==e0 && hw_o1==e1 && hw_o2==e2 && hw_o3==e3);
    uart_puts("ACC: ");
    if(hw_pass) uart_puts("PASS "); else uart_puts("FAIL ");
    uart_putdec(hw_cy); uart_puts(" cy\n");

    return isa_pass && hw_pass;
}

int main() {
    UART_TXCTRL = 1;

    uint8_t key[16]={0x00,0x01,0x02,0x03,0x04,0x05,0x06,0x07,
                     0x08,0x09,0x0a,0x0b,0x0c,0x0d,0x0e,0x0f};
    uint32_t rk[44];
    aes_key_expand(key, rk);

    uint32_t k0=0x00010203, k1=0x04050607,
             k2=0x08090a0b, k3=0x0c0d0e0f;

    int pass = 1;

    // Test 1: NIST FIPS 197
    uint8_t pt1[16]={0x00,0x11,0x22,0x33,0x44,0x55,0x66,0x77,
                     0x88,0x99,0xaa,0xbb,0xcc,0xdd,0xee,0xff};
    uint8_t ex1[16]={0x69,0xc4,0xe0,0xd8,0x6a,0x7b,0x04,0x30,
                     0xd8,0xcd,0xb7,0x80,0x70,0xb4,0xc5,0x5a};
    pass &= run_test("Test 1 FIPS197", pt1, ex1,
        0x00112233,0x44556677,0x8899aabb,0xccddeeff,
        0x69c4e0d8,0x6a7b0430,0xd8cdb780,0x70b4c55a,
        rk, k0,k1,k2,k3);

    // Test 2: viva computadore
    uint8_t pt2[16]={'v','i','v','a',' ','c','o','m',
                     'p','u','t','a','d','o','r','e'};
    uint8_t ex2[16]={0x5b,0xd5,0xdf,0x94,0x6d,0x29,0xed,0x31,
                     0x69,0xdc,0x02,0xf9,0x0f,0x71,0xc4,0xbf};
    pass &= run_test("Test 2 MSG1", pt2, ex2,
        0x76697661,0x20636f6d,0x70757461,0x646f7265,
        0x5bd5df94,0x6d29ed31,0x69dc02f9,0x0f71c4bf,
        rk, k0,k1,k2,k3);

    // Test 3: s, viva CE 2026!
    uint8_t pt3[16]={'s',',',' ','v','i','v','a',' ',
                     'C','E',' ','2','0','2','6','!'};
    uint8_t ex3[16]={0xac,0xd8,0xbf,0x11,0x09,0x5d,0x0f,0x68,
                     0xd0,0x75,0x1f,0xb6,0xf5,0xd8,0x19,0x1b};
    pass &= run_test("Test 3 MSG2", pt3, ex3,
        0x732c2076,0x69766120,0x43452032,0x30323621,
        0xacd8bf11,0x095d0f68,0xd0751fb6,0xf5d8191b,
        rk, k0,k1,k2,k3);

    if(pass) uart_puts("ALL PASS\n");
    else     uart_puts("FAIL\n");

    return pass ? 0 : 1;
}
