OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
    . = 0x80010000;
    .text : { *(.text.start) *(.text*) }
    .rodata : { *(.rodata*) }
    .data : { *(.data*) }
    .bss : { *(.bss*) }
    . = ALIGN(64);
    .tohost : { *(.tohost) }
    . = ALIGN(16);
    . += 0x8000;
    _stack_top = .;
}
