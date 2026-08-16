#include <stdio.h>
#include <stdint.h>
#include <string.h>

// SHA256S1: CUSTOM2_RD_RS1, opcode=1011011, funct3=110
#define XCRY_SHA256S1(rd, rs1) \
    __asm__ volatile (".insn r 0x5b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256S0: CUSTOM0_RD_RS1, opcode=0001011, funct3=110
#define XCRY_SHA256S0(rd, rs1) \
    __asm__ volatile (".insn r 0x0b, 0x6, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256CH: CUSTOM0_RD_RS1_RS2, opcode=0001011, funct3=111
#define XCRY_SHA256CH(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x0b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

// SHA256MAJ: CUSTOM2_RD_RS1_RS2, opcode=1011011, funct3=111
#define XCRY_SHA256MAJ(rd, rs1, rs2) \
    __asm__ volatile (".insn r 0x5b, 0x7, 0x00, %0, %1, %2" \
                      : "=r"(rd) : "r"(rs1), "r"(rs2))

// SHA256SIG0: CUSTOM0_RD, opcode=0001011, funct3=100
#define XCRY_SHA256SIG0(rd, rs1) \
    __asm__ volatile (".insn r 0x0b, 0x4, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// SHA256SIG1: CUSTOM2_RD, opcode=1011011, funct3=100
#define XCRY_SHA256SIG1(rd, rs1) \
    __asm__ volatile (".insn r 0x5b, 0x4, 0x00, %0, %1, zero" \
                      : "=r"(rd) : "r"(rs1))

// Constantes SHA256
static const uint32_t K[64] = {
    0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,
    0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
    0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,
    0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
    0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,
    0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
    0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,
    0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
    0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,
    0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
    0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,
    0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
    0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,
    0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
    0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,
    0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
};

// Valores iniciales SHA256
static const uint32_t H0[8] = {
    0x6a09e667,0xbb67ae85,0x3c6ef372,0xa54ff53a,
    0x510e527f,0x9b05688c,0x1f83d9ab,0x5be0cd19
};

void sha256_hw(const uint8_t *msg, uint32_t len, uint32_t *hash) {
    // Copiar valores iniciales
    uint32_t h[8];
    for(int i=0;i<8;i++) h[i]=H0[i];

    // Padding
    uint8_t block[64];
    uint32_t total_bits = len * 8;
    memcpy(block, msg, len);
    block[len] = 0x80;
    memset(block+len+1, 0, 64-len-1);
    // longitud en big-endian al final
    block[60] = (total_bits>>24)&0xff;
    block[61] = (total_bits>>16)&0xff;
    block[62] = (total_bits>>8)&0xff;
    block[63] = total_bits&0xff;

    // Message schedule W[0..63]
    uint32_t W[64];
    for(int i=0;i<16;i++) {
        W[i] = ((uint32_t)block[i*4]<<24) | ((uint32_t)block[i*4+1]<<16) |
               ((uint32_t)block[i*4+2]<<8) | block[i*4+3];
    }
    for(int i=16;i<64;i++) {
        uint64_t sig1=0, sig0=0;
        XCRY_SHA256SIG1(sig1, (uint64_t)W[i-2]);
        XCRY_SHA256SIG0(sig0, (uint64_t)W[i-15]);
        W[i] = (uint32_t)sig1 + W[i-7] + (uint32_t)sig0 + W[i-16];
    }

    // 64 rondas de compresion
    uint32_t a=h[0],b=h[1],c=h[2],d=h[3],e=h[4],f=h[5],g=h[6],hh=h[7];

    for(int i=0;i<64;i++) {
        uint64_t s1=0, ch=0, s0=0, maj=0;

        XCRY_SHA256S1(s1, (uint64_t)e);
        uint64_t fg = ((uint64_t)g<<32)|(uint64_t)f;
        XCRY_SHA256CH(ch, (uint64_t)e, fg);
        uint32_t T1 = hh + (uint32_t)s1 + (uint32_t)ch + K[i] + W[i];

        XCRY_SHA256S0(s0, (uint64_t)a);
        uint64_t bc = ((uint64_t)c<<32)|(uint64_t)b;
        XCRY_SHA256MAJ(maj, (uint64_t)a, bc);
        uint32_t T2 = (uint32_t)s0 + (uint32_t)maj;

        hh=g; g=f; f=e; e=d+T1;
        d=c; c=b; b=a; a=T1+T2;
    }

    hash[0]=h[0]+a; hash[1]=h[1]+b; hash[2]=h[2]+c; hash[3]=h[3]+d;
    hash[4]=h[4]+e; hash[5]=h[5]+f; hash[6]=h[6]+g; hash[7]=h[7]+hh;
}

int main() {
    // SHA256("abc") conocido
    const char *msg = "abc";
    uint32_t expected[8] = {
        0xba7816bf,0x8f01cfea,0x414140de,0x5dae2223,
        0xb00361a3,0x96177a9c,0xb410ff61,0xf20015ad
    };

    uint32_t hash[8];
    sha256_hw((const uint8_t*)msg, strlen(msg), hash);

    printf("SHA256(\"abc\"):\n");
    printf("hw:  ");
    for(int i=0;i<8;i++) printf("%08x",hash[i]);
    printf("\n");
    printf("exp: ");
    for(int i=0;i<8;i++) printf("%08x",expected[i]);
    printf("\n");

    int ok=1;
    for(int i=0;i<8;i++) if(hash[i]!=expected[i]) ok=0;
    printf("\n%s\n", ok?"PASS":"FAIL");
    return ok?0:1;
}
