"""Unit tests for ShiftRows stage.

Expected outputs in known-vector tests are taken from NIST FIPS-197
(Advanced Encryption Standard), Appendix C.
"""

import unittest
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_datapath.shift_rows import ShiftRows


def hb(s: str) -> bytes:
    """Helper: hex string to bytes."""
    return bytes.fromhex(s)


class TestShiftRows(unittest.TestCase):

    def setUp(self):
        self.sr = ShiftRows()

    # -----------------------------------------------------------
    # Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
    # Round 1 ShiftRows
    # IN  (after Round 1 SubBytes):   63cab7040953d051cd60e0e7ba70e18c
    # OUT (after ShiftRows):           6353e08c0960e104cd70b751bacad0e7
    # -----------------------------------------------------------
    def test_fips197_appc1_round1(self):
        state    = hb("63cab7040953d051cd60e0e7ba70e18c")
        expected = hb("6353e08c0960e104cd70b751bacad0e7")
        self.assertEqual(self.sr.apply(state), expected)

    # -----------------------------------------------------------
    # Test 2: FIPS-197 Appendix C.1, AES-128 Example (page 41)
    # Round 2 ShiftRows
    # IN  (after Round 2 SubBytes):   a761ca9b97be8b45d8ad1a611fc97369
    # OUT (after ShiftRows):           a7be1a6997ad739bd8c9ca451f618b61
    # -----------------------------------------------------------
    def test_fips197_appc1_round2(self):
        state    = hb("a761ca9b97be8b45d8ad1a611fc97369")
        expected = hb("a7be1a6997ad739bd8c9ca451f618b61")
        self.assertEqual(self.sr.apply(state), expected)

    # -----------------------------------------------------------
    # Test 3: All-zero input
    # ShiftRows of all zeros must remain all zeros
    # -----------------------------------------------------------
    def test_all_zero_input(self):
        state    = hb("00000000000000000000000000000000")
        expected = hb("00000000000000000000000000000000")
        self.assertEqual(self.sr.apply(state), expected)

    # -----------------------------------------------------------
    # Test 4: All-0xFF input
    # ShiftRows of all 0xFF must remain all 0xFF
    # -----------------------------------------------------------
    def test_all_ff_input(self):
        state    = hb("ffffffffffffffffffffffffffffffff")
        expected = hb("ffffffffffffffffffffffffffffffff")
        self.assertEqual(self.sr.apply(state), expected)

    # -----------------------------------------------------------
    # Test 5: Idempotency — applying ShiftRows 4 times must
    # return the original state (each row shifts left by its
    # row index mod 4, so 4 applications = identity)
    # -----------------------------------------------------------
    def test_idempotency(self):
        original = hb("deadbeefcafebabe0123456789abcdef")
        state = original
        for _ in range(4):
            state = self.sr.apply(state)
        self.assertEqual(state, original)

    # -----------------------------------------------------------
    # Test 6: Output length is always 16 bytes
    # -----------------------------------------------------------
    def test_output_length(self):
        state = hb("63cab7040953d051cd60e0e7ba70e18c")
        self.assertEqual(len(self.sr.apply(state)), 16)


if __name__ == "__main__":
    unittest.main(verbosity=2)