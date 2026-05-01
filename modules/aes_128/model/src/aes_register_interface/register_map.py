"""Register map and address decode helpers for AES MMIO interface."""

KEY_BASE = 0x00
DATA_IN_BASE = 0x10
CTRL_REG = 0x20
STAT_REG = 0x24
DATA_OUT_BASE = 0x28

WORD_STRIDE = 0x04

CTRL_START = 1 << 0
CTRL_RESET = 1 << 1

STAT_BUSY = 1 << 0
STAT_DATA_READY = 1 << 1


def u32(value: int) -> int:
    return value & 0xFFFFFFFF


def validate_word_offset(offset: int) -> None:
    if offset < 0 or offset % WORD_STRIDE != 0:
        raise ValueError(f"Offset must be 32-bit aligned: 0x{offset:X}")


def is_window(offset: int, base: int) -> bool:
    return base <= offset <= base + 3 * WORD_STRIDE


def word_index(offset: int, base: int) -> int:
    return (offset - base) // WORD_STRIDE
