// Payload for the UART boot test (fw/ci/uart_boot.sh). It is linked at
// 0x80010000 with payload.ld but without startup.S: fw/bootloader/bootloader.c
// receives it over the UART, copies it there and calls it.
//
// The simulator only watches the bootloader's tohost, whose address is passed
// in BOOT_TOHOST at build time. Writing 1 there ends the run with PASS, which
// can only happen if the payload arrived intact and ran.
#include "ci.h"

#ifndef BOOT_TOHOST
#error "BOOT_TOHOST must be the address of tohost in bootloader.elf"
#endif

__attribute__((section(".text.start"), noreturn)) void _start(void) {
    CI_SCRATCH[0] = CI_PASS;
    CI_SCRATCH[1] = 0xB007;  // marker: payload ran
    *(volatile uint64_t *)BOOT_TOHOST = 1;
    for (;;) ;
}
