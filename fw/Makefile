# Compila todo el firmware. Requiere el toolchain: `source chipyard/env.sh`.
#
#   make -C fw                 # todo, en build/fw/normal/
#   make -C fw FAST=1          # espera de UART corta (simulación), en build/fw/fast/
#   make -C fw tests|benchmarks|bootloader|isa-pk
#
# Bare-metal (tests/, benchmarks/, bootloader/): startup.S + bootloader.ld en 0x80000000;
# hello_payload usa payload.ld (0x80010000) para cargarse con el bootloader.
# isa-pk/: programas con printf que corren sobre el proxy kernel (isa-pk/pk/pk_custom).

CROSS ?= riscv64-unknown-elf-
CC    := $(CROSS)gcc
FAST  ?= 0
O     ?= ../build/fw/$(if $(filter 1,$(FAST)),fast,normal)

ARCH     := -march=rv64gc -mabi=lp64d
# -mcmodel=medany es obligatorio: el código vive en 0x80000000, fuera del alcance de medlow.
# Sin libc (-nostdlib): el firmware no la usa, y así compila también con el gcc de apt
# (gcc-riscv64-unknown-elf), que no trae libc. Genera el mismo código que con -static -nostartfiles.
BM_FLAGS := -O0 -static -nostdlib -mcmodel=medany $(ARCH) -Wl,--no-warn-rwx-segments
BM_LIBS  := -lgcc
ifeq ($(FAST),1)
BM_FLAGS += -DUART_DRAIN_ITERS=200000
endif
PK_FLAGS := -O0 $(ARCH)

TESTS := $(basename $(notdir $(wildcard tests/*.c)))
BENCH := $(basename $(notdir $(wildcard benchmarks/*.c)))
ISAPK := $(basename $(notdir $(wildcard isa-pk/*.c)))

.PHONY: all tests benchmarks bootloader isa-pk clean
all: tests benchmarks bootloader isa-pk

tests:      $(TESTS:%=$(O)/%.elf)
benchmarks: $(BENCH:%=$(O)/%.elf)
bootloader: $(O)/bootloader.elf $(O)/hello_payload.elf
isa-pk:     $(ISAPK:%=$(O)/isa-pk/%.elf)

BM_DEPS := common/startup.S common/bootloader.ld | $(O)

$(O)/%.elf: tests/%.c $(BM_DEPS)
	$(CC) $(BM_FLAGS) -T common/bootloader.ld -o $@ common/startup.S $< $(BM_LIBS)

$(O)/%.elf: benchmarks/%.c $(BM_DEPS)
	$(CC) $(BM_FLAGS) -T common/bootloader.ld -o $@ common/startup.S $< $(BM_LIBS)

$(O)/bootloader.elf: bootloader/bootloader.c $(BM_DEPS)
	$(CC) $(BM_FLAGS) -T common/bootloader.ld -o $@ common/startup.S $< $(BM_LIBS)

$(O)/hello_payload.elf: bootloader/hello_payload.c common/startup.S common/payload.ld | $(O)
	$(CC) $(BM_FLAGS) -T common/payload.ld -o $@ common/startup.S $< $(BM_LIBS)

$(O)/isa-pk/%.elf: isa-pk/%.c | $(O)/isa-pk
	$(CC) $(PK_FLAGS) -o $@ $<

$(O) $(O)/isa-pk:
	mkdir -p $@

clean:
	rm -rf ../build/fw/normal ../build/fw/fast
