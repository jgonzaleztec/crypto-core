"""Unit tests for ShiftRows stage.

Expected outputs in known-vector tests are taken from NIST FIPS-197
(Advanced Encryption Standard), Appendix C.
"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_datapath.shift_rows import ShiftRows


def hex_bytes(s):
    return bytes.fromhex(s)


class TestShiftRows(unittest.TestCase):
    """Validate ShiftRows transformation and input constraints."""

    def setUp(self):
        self.op = ShiftRows()

    def test_apply_known_vector(self):
        """Validate ShiftRows output from FIPS-197 Appendix C."""
        state = hex_bytes("63cab7040953d051cd60e0e7ba70e18c")
        expected = hex_bytes("6353e08c0960e104cd70b751bacad0e7")

        out = self.op.apply(state)
        self.assertEqual(out, expected)

    def test_reject_invalid_state_length(self):
        """Reject states that are not exactly 16 bytes long."""
        with self.assertRaises(AssertionError):
            self.op.apply(b"\x00" * 15)


if __name__ == "__main__":
    unittest.main()