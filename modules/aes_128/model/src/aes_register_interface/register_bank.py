"""Register-bank abstraction for AES MMIO interface."""

from . import register_map as rm


class AESRegisterBank:
    """Store and expose all software-visible MMIO register values."""

    def __init__(self):
        self.reset()

    def reset(self) -> None:
        self.key_regs = [0, 0, 0, 0]
        self.data_in_regs = [0, 0, 0, 0]
        self.data_out_regs = [0, 0, 0, 0]
        self.ctrl_reg = 0
        self.stat_reg = 0

    def read(self, offset: int) -> int:
        if rm.is_window(offset, rm.KEY_BASE):
            return self.key_regs[rm.word_index(offset, rm.KEY_BASE)]

        if rm.is_window(offset, rm.DATA_IN_BASE):
            return self.data_in_regs[rm.word_index(offset, rm.DATA_IN_BASE)]

        if offset == rm.CTRL_REG:
            return self.ctrl_reg

        if offset == rm.STAT_REG:
            return self.stat_reg

        if rm.is_window(offset, rm.DATA_OUT_BASE):
            return self.data_out_regs[rm.word_index(offset, rm.DATA_OUT_BASE)]

        raise ValueError(f"Unsupported read offset: 0x{offset:02X}")

    def write_data(self, offset: int, value: int) -> bool:
        """Write data register windows; return True if offset matched."""
        if rm.is_window(offset, rm.KEY_BASE):
            self.key_regs[rm.word_index(offset, rm.KEY_BASE)] = rm.u32(value)
            return True

        if rm.is_window(offset, rm.DATA_IN_BASE):
            self.data_in_regs[rm.word_index(offset, rm.DATA_IN_BASE)] = rm.u32(value)
            return True

        return False

    def get_key_block(self) -> bytes:
        return self._word_list_to_bytes(self.key_regs)

    def get_data_in_block(self) -> bytes:
        return self._word_list_to_bytes(self.data_in_regs)

    def set_data_out_block(self, block: bytes) -> None:
        self.data_out_regs = self._bytes_to_word_list(block)

    @staticmethod
    def _word_list_to_bytes(words):
        return b"".join(w.to_bytes(4, byteorder="big") for w in words)

    @staticmethod
    def _bytes_to_word_list(block):
        return [
            int.from_bytes(block[i:i + 4], byteorder="big")
            for i in range(0, 16, 4)
        ]
