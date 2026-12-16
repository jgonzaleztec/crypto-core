// mem.c -- memcpy/memset for programs built with -nostdlib: GCC may emit
// calls to them (struct copies, copy loops). Weak, so a program can define
// its own.
#include <stddef.h>
#include <stdint.h>

__attribute__((weak)) void *memcpy(void *d, const void *s, size_t n) {
    uint8_t *dp = d;
    const uint8_t *sp = s;
    while (n--) *dp++ = *sp++;
    return d;
}

__attribute__((weak)) void *memset(void *d, int c, size_t n) {
    uint8_t *dp = d;
    while (n--) *dp++ = (uint8_t)c;
    return d;
}
