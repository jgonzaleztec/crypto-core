"""Top-level MMIO interface wiring AES hardware-abstraction blocks."""

from . import register_map as rm
from src.aes_datapath.aes_core import AES128Core
from .register_bank import AESRegisterBank
from .sbox import AES_SBOX


class AES128RegisterInterface:
    """Memory-mapped register model for AES-128 accelerator control.

    Register map:
      0x00-0x0C: KEY_REG[0..3]
      0x10-0x1C: DATA_IN[0..3]
      0x20: CTRL_REG (bit0=start, bit1=reset)
      0x24: STAT_REG (bit0=busy, bit1=data_ready)
      0x28-0x34: DATA_OUT[0..3]
    """

    KEY_BASE = rm.KEY_BASE
    DATA_IN_BASE = rm.DATA_IN_BASE
    CTRL_REG = rm.CTRL_REG
    STAT_REG = rm.STAT_REG
    DATA_OUT_BASE = rm.DATA_OUT_BASE

    WORD_STRIDE = rm.WORD_STRIDE

    CTRL_START = rm.CTRL_START
    CTRL_RESET = rm.CTRL_RESET

    STAT_BUSY = rm.STAT_BUSY
    STAT_DATA_READY = rm.STAT_DATA_READY

    def __init__(self, sbox=None):
        active_sbox = list(sbox) if sbox is not None else list(AES_SBOX)
        self._bank = AESRegisterBank()
        self._core = AES128Core(active_sbox)

    def write(self, offset: int, value: int) -> None:
        """Write a 32-bit value to a mapped register offset."""
        rm.validate_word_offset(offset)
        value = rm.u32(value)

        if self._bank.write_data(offset, value):
            return

        if offset == self.CTRL_REG:
            self._bank.ctrl_reg = value
            if value & self.CTRL_RESET:
                self._reset_registers()
                return
            if value & self.CTRL_START:
                self._run_encryption()
            return

        if offset == self.STAT_REG:
            # Status register is read-only from software perspective.
            return

        if rm.is_window(offset, self.DATA_OUT_BASE):
            # Output registers are read-only.
            return

        raise ValueError(f"Unsupported write offset: 0x{offset:02X}")

    def read(self, offset: int) -> int:
        """Read a 32-bit value from a mapped register offset."""
        rm.validate_word_offset(offset)
        return self._bank.read(offset)

    def _reset_registers(self) -> None:
        self._bank.reset()

    def _run_encryption(self) -> None:
        key = self._bank.get_key_block()
        data_in = self._bank.get_data_in_block()

        self._bank.stat_reg |= self.STAT_BUSY
        self._bank.stat_reg &= ~self.STAT_DATA_READY

        ciphertext = self._core.encrypt_block(data_in, key)
        self._bank.set_data_out_block(ciphertext)

        self._bank.stat_reg &= ~self.STAT_BUSY
        self._bank.stat_reg |= self.STAT_DATA_READY

        # Start is edge-like in this model; clear after operation completes.
        self._bank.ctrl_reg &= ~self.CTRL_START