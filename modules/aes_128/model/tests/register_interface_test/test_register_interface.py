"""Unit tests for AES-128 register interface model."""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_register_interface import AES128RegisterInterface


class TestAES128RegisterInterface(unittest.TestCase):
    """Validate MMIO map, control behavior, and full AES execution."""

    def setUp(self):
        self.regs = AES128RegisterInterface()

    @staticmethod
    def _u32_words(block: bytes):
        """Helper: split a 16-byte block into four 32-bit big-endian words."""
        return [int.from_bytes(block[i:i + 4], "big") for i in range(0, 16, 4)]

    def _write_block(self, base: int, block: bytes):
        """Helper: write a 16-byte block into four consecutive MMIO words."""
        for i, word in enumerate(self._u32_words(block)):
            self.regs.write(base + i * 4, word)

    def _read_block(self, base: int):
        """Helper: read four consecutive MMIO words as one 16-byte block."""
        words = [self.regs.read(base + i * 4) for i in range(4)]
        return b"".join(w.to_bytes(4, "big") for w in words)

    # -----------------------------------------------------------
    # Test 1: FIPS-197 Appendix C.1, AES-128 Example
    # Full-block encryption triggered from CTRL_REG bit0 (start)
    # IN  (plaintext) : 00112233445566778899aabbccddeeff
    # KEY             : 000102030405060708090a0b0c0d0e0f
    # OUT (ciphertext): 69c4e0d86a7b0430d8cdb78070b4c55a
    #
    # Reference note (same vector family):
    # Initial AddRoundKey (round 0) output is 00102030405060708090a0b0c0d0e0f0
    # -----------------------------------------------------------
    def test_encrypt_on_start_sets_data_ready(self):
        key = bytes.fromhex("000102030405060708090a0b0c0d0e0f")
        plaintext = bytes.fromhex("00112233445566778899aabbccddeeff")
        expected_ciphertext = bytes.fromhex("69c4e0d86a7b0430d8cdb78070b4c55a")

        self._write_block(self.regs.KEY_BASE, key)
        self._write_block(self.regs.DATA_IN_BASE, plaintext)

        self.regs.write(self.regs.CTRL_REG, self.regs.CTRL_START)

        status = self.regs.read(self.regs.STAT_REG)
        self.assertEqual(status & self.regs.STAT_BUSY, 0)
        self.assertNotEqual(status & self.regs.STAT_DATA_READY, 0)

        out = self._read_block(self.regs.DATA_OUT_BASE)
        self.assertEqual(out, expected_ciphertext)

        # Start bit self-clears in this model once encryption completes.
        self.assertEqual(self.regs.read(self.regs.CTRL_REG) & self.regs.CTRL_START, 0)

    # -----------------------------------------------------------
    # Test 2: Control reset behavior
    # Writing CTRL_REG bit1 (reset) clears all exposed registers:
    # KEY_REG[0..3], DATA_IN[0..3], DATA_OUT[0..3], CTRL_REG, STAT_REG
    # -----------------------------------------------------------
    def test_reset_clears_registers_and_status(self):
        self.regs.write(self.regs.KEY_BASE + 0x0, 0xDEADBEEF)
        self.regs.write(self.regs.DATA_IN_BASE + 0x0, 0xA5A5A5A5)
        self.regs.write(self.regs.CTRL_REG, self.regs.CTRL_START)

        self.regs.write(self.regs.CTRL_REG, self.regs.CTRL_RESET)

        for i in range(4):
            self.assertEqual(self.regs.read(self.regs.KEY_BASE + i * 4), 0)
            self.assertEqual(self.regs.read(self.regs.DATA_IN_BASE + i * 4), 0)
            self.assertEqual(self.regs.read(self.regs.DATA_OUT_BASE + i * 4), 0)

        self.assertEqual(self.regs.read(self.regs.CTRL_REG), 0)
        self.assertEqual(self.regs.read(self.regs.STAT_REG), 0)

    # -----------------------------------------------------------
    # Test 3: MMIO alignment checks
    # Unaligned 32-bit accesses must raise ValueError
    # -----------------------------------------------------------
    def test_unaligned_offset_raises_value_error(self):
        with self.assertRaises(ValueError):
            self.regs.write(0x01, 0x1234)

        with self.assertRaises(ValueError):
            self.regs.read(0x03)


if __name__ == "__main__":
    unittest.main()
