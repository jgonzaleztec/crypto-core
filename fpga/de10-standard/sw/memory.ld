/* memory.ld -- the board's memory layout, the one place that defines it.
 *
 * Main memory: axi4_ram at 0x8000_0000 (rtl/top_rocket.sv, ADDR_BITS = 16,
 * so 64 KB; change both together). Fixed layout (docs/HSM_POC.md, 5.1):
 *   LOADER  first 4 KB: the UART loader (later BL1), with its own stack
 *   APP     the rest: the application, its stack at the end of memory
 * Included by loader/loader.ld and payload/payload.ld (ld -L sw).
 */
MEMORY {
    LOADER (rwx) : ORIGIN = 0x80000000, LENGTH = 4K
    APP    (rwx) : ORIGIN = 0x80001000, LENGTH = 64K - 4K
}
