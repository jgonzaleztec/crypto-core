/* payload.ld -- programs loaded by the UART loader (host/load.py): the APP
 * region of sw/memory.ld, stack at the end of memory. */
OUTPUT_ARCH(riscv)
ENTRY(_start)
INCLUDE memory.ld

MIN_STACK = 4K;

SECTIONS {
    .text   : { *(.text.start) *(.text*) } > APP
    .rodata : { *(.rodata*) *(.srodata*) } > APP
    .data   : { *(.data*) *(.sdata*) } > APP
    .bss    : { . = ALIGN(8); _bss_start = .; *(.bss*) *(.sbss*) *(COMMON) . = ALIGN(8); _bss_end = .; } > APP
    _stack_top = ORIGIN(APP) + LENGTH(APP);
    ASSERT(_bss_end + MIN_STACK <= _stack_top, "program too large: it must leave 4 KB of stack below the end of RAM")
    _loader = ORIGIN(LOADER);
    /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame*) }
}
