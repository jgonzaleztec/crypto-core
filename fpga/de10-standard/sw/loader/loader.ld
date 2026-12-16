/* loader.ld -- the UART loader, inside the LOADER region (sw/memory.ld). */
OUTPUT_ARCH(riscv)
ENTRY(_start)
INCLUDE memory.ld

LOADER_STACK = 1K;

SECTIONS {
    .text   : { *(.text.start) *(.text*) } > LOADER
    .rodata : { *(.rodata*) *(.srodata*) } > LOADER
    .data   : { *(.data*) *(.sdata*) } > LOADER
    .bss    : { . = ALIGN(8); _bss_start = .; *(.bss*) *(.sbss*) *(COMMON) . = ALIGN(8); _bss_end = .; } > LOADER
    _stack_top = ORIGIN(LOADER) + LENGTH(LOADER);
    ASSERT(_bss_end + LOADER_STACK <= _stack_top, "loader too large: it must leave 1 KB of stack in the LOADER region")

    /* Used by the loader and by scripts/build-sw.sh */
    _app_base = ORIGIN(APP);
    _ram_end  = ORIGIN(APP) + LENGTH(APP);
    /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame*) }
}
