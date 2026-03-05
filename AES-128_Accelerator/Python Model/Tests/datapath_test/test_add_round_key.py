"""Unit tests for AddRoundKey stage.

Expected outputs in known-vector tests are taken from NIST FIPS-197
(Advanced Encryption Standard), Appendix C.
"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_datapath.add_round_key import AddRoundKey


def hex_bytes(s):
    return bytes.fromhex(s)


class TestAddRoundKey(unittest.TestCase):
    """Validate AddRoundKey behavior and basic input constraints."""

    def setUp(self):
        self.op = AddRoundKey()

    def test_apply_known_vector(self):
        """Validate round-1 AddRoundKey output from FIPS-197 Appendix C."""
        state = hex_bytes("5f72641557f5bc92f7be3b291db9f91a")
        round_key = hex_bytes("d6aa74fdd2af72fadaa678f1d6ab76fe")
        expected = hex_bytes("89d810e8855ace682d1843d8cb128fe4")

        out = self.op.apply(state, round_key)
        self.assertEqual(out, expected)

    def test_reject_invalid_state_length(self):
        """Reject states that are not exactly 16 bytes long."""
        with self.assertRaises(AssertionError):
            self.op.apply(b"\x00" * 15, b"\x00" * 16)

    def test_reject_invalid_key_length(self):
        """Reject round keys that are not exactly 16 bytes long."""
        with self.assertRaises(AssertionError):
            self.op.apply(b"\x00" * 16, b"\x00" * 15)


if __name__ == "__main__":
    unittest.main()