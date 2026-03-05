"""Unit tests for MixColumns stage.

Expected outputs in known-vector tests are taken from NIST FIPS-197
(Advanced Encryption Standard), Appendix C.
"""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_datapath.mix_columns import MixColumns


def hex_bytes(s):
    return bytes.fromhex(s)


class TestMixColumns(unittest.TestCase):
    """Validate MixColumns transformation and input constraints."""

    def setUp(self):
        self.op = MixColumns()

    def test_apply_known_vector(self):
        """Validate state MixColumns output from FIPS-197 Appendix C."""
        state = hex_bytes("6353e08c0960e104cd70b751bacad0e7")
        expected = hex_bytes("5f72641557f5bc92f7be3b291db9f91a")

        out = self.op.apply(state)
        self.assertEqual(out, expected)

    def test_mix_single_column_known_vector(self):
        """Validate single-column MixColumns example from FIPS-197."""
        column = hex_bytes("d4bf5d30")
        expected = hex_bytes("046681e5")

        out = self.op.mix_column(column)
        self.assertEqual(out, expected)

    def test_reject_invalid_state_length(self):
        """Reject states that are not exactly 16 bytes long."""
        with self.assertRaises(AssertionError):
            self.op.apply(b"\x00" * 15)


if __name__ == "__main__":
    unittest.main()