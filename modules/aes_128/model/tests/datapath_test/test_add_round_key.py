"""Unit tests for AddRoundKey stage.

Expected outputs in known-vector tests are taken from NIST FIPS-197
(Advanced Encryption Standard), Appendix C.
"""

import unittest
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from src.aes_datapath.add_round_key import AddRoundKey


def hb(s: str) -> bytes:
    """Helper: hex string to bytes."""
    return bytes.fromhex(s)


class TestAddRoundKey(unittest.TestCase):

    def setUp(self):
        self.ark = AddRoundKey()

    # -----------------------------------------------------------
    # Test 1: FIPS-197 Appendix C.1, AES-128 Example (page 41)
    # Initial round key addition (Round 0)
    # IN  (plaintext) : 00112233445566778899aabbccddeeff
    # KEY (round key) : 000102030405060708090a0b0c0d0e0f
    # OUT             : 00102030405060708090a0b0c0d0e0f0
    # -----------------------------------------------------------
    def test_fips197_appc1_round0(self):
        state     = hb("00112233445566778899aabbccddeeff")
        round_key = hb("000102030405060708090a0b0c0d0e0f")
        expected  = hb("00102030405060708090a0b0c0d0e0f0")
        self.assertEqual(self.ark.apply(state, round_key), expected)

    # -----------------------------------------------------------
    # Test 2: FIPS-197 Appendix C.1, AES-128 Example (page 41)
    # Round 1 AddRoundKey
    # IN  (after Round 1 MixColumns): 5f72641557f5bc92f7be3b291db9f91a
    # KEY (round key 1):              d6aa74fdd2af72fadaa678f1d6ab76fe
    # OUT                           : 89d810e8855ace682d1843d8cb128fe4
    # -----------------------------------------------------------
    def test_fips197_appc1_round1(self):
        state     = hb("5f72641557f5bc92f7be3b291db9f91a")
        round_key = hb("d6aa74fdd2af72fadaa678f1d6ab76fe")
        expected  = hb("89d810e8855ace682d1843d8cb128fe4")
        self.assertEqual(self.ark.apply(state, round_key), expected)

    # -----------------------------------------------------------
    # Test 3: All-zero state XOR all-zero key = all-zero
    # -----------------------------------------------------------
    def test_zero_xor_zero(self):
        state     = hb("00000000000000000000000000000000")
        round_key = hb("00000000000000000000000000000000")
        expected  = hb("00000000000000000000000000000000")
        self.assertEqual(self.ark.apply(state, round_key), expected)

    # -----------------------------------------------------------
    # Test 4: All-zero state XOR key = key (identity property)
    # -----------------------------------------------------------
    def test_zero_state_xor_key(self):
        state     = hb("00000000000000000000000000000000")
        round_key = hb("00102030405060708090a0b0c0d0e0f0")
        self.assertEqual(self.ark.apply(state, round_key), round_key)

    # -----------------------------------------------------------
    # Test 5: state XOR all-ones key = ~state (inversion)
    # -----------------------------------------------------------
    def test_xor_all_ones_inverts(self):
        state     = hb("aaaaaaaaaaaaaaaa5555555555555555")
        round_key = hb("ffffffffffffffffffffffffffffffff")
        expected  = hb("5555555555555555aaaaaaaaaaaaaaaa")
        self.assertEqual(self.ark.apply(state, round_key), expected)

    # -----------------------------------------------------------
    # Test 6: Involution — ARK(ARK(s,k),k) == s
    # XOR is its own inverse
    # -----------------------------------------------------------
    def test_involution(self):
        state     = hb("00112233445566778899aabbccddeeff")
        round_key = hb("000102030405060708090a0b0c0d0e0f")
        self.assertEqual(
            self.ark.apply(self.ark.apply(state, round_key), round_key),
            state
        )

    # -----------------------------------------------------------
    # Test 7: Commutativity — ARK(s,k) == ARK(k,s)
    # XOR is commutative
    # -----------------------------------------------------------
    def test_commutativity(self):
        state     = hb("00112233445566778899aabbccddeeff")
        round_key = hb("000102030405060708090a0b0c0d0e0f")
        self.assertEqual(
            self.ark.apply(state, round_key),
            self.ark.apply(round_key, state)
        )

    # -----------------------------------------------------------
    # Test 8: Single bit flip in key flips exactly that bit
    # -----------------------------------------------------------
    def test_bitflip(self):
        s        = bytes.fromhex("aaaaaaaaaaaaaaaa5555555555555555")
        k        = bytes.fromhex("0f0f0f0f0f0f0f0ff0f0f0f0f0f0f0f0")
        base_out = self.ark.apply(s, k)

        for bit_idx in range(128):
            byte_idx  = bit_idx // 8
            bit_in_byte = bit_idx % 8
            k_flipped = bytearray(k)
            k_flipped[byte_idx] ^= (1 << bit_in_byte)

            out_flipped  = self.ark.apply(s, bytes(k_flipped))
            expected_out = bytearray(base_out)
            expected_out[byte_idx] ^= (1 << bit_in_byte)

            self.assertEqual(
                out_flipped, bytes(expected_out),
                msg=f"bitflip failed at bit {bit_idx}"
            )

    # -----------------------------------------------------------
    # Test 9: Output length is always 16 bytes
    # -----------------------------------------------------------
    def test_output_length(self):
        state     = hb("00112233445566778899aabbccddeeff")
        round_key = hb("000102030405060708090a0b0c0d0e0f")
        self.assertEqual(len(self.ark.apply(state, round_key)), 16)


if __name__ == "__main__":
    unittest.main(verbosity=2)