"""Composable AES datapath orchestration for round operations."""

from .sub_bytes import SubBytes
from .shift_rows import ShiftRows
from .mix_columns import MixColumns
from .add_round_key import AddRoundKey

class AESDatapath:
    """Combine AES primitive stages into configurable round execution."""

    def __init__(self, sbox):
        """Initialize all AES stage operators.

        Args:
            sbox: Sequence of 256 integers used by SubBytes.
        """
        self.subbytes = SubBytes(sbox)
        self.shiftrows = ShiftRows()
        self.mixcolumns = MixColumns()
        self.addroundkey = AddRoundKey()

    def apply(self, state, round_key, use_subbytes,
              use_shiftrows, use_mixcolumns):
        """Apply enabled AES stages in round order.

        Stage order is SubBytes -> ShiftRows -> MixColumns -> AddRoundKey,
        where the first three are optional through boolean flags.

        Args:
            state: Input AES state as 16 bytes.
            round_key: Round key as 16 bytes.
            use_subbytes: Whether to apply SubBytes.
            use_shiftrows: Whether to apply ShiftRows.
            use_mixcolumns: Whether to apply MixColumns.

        Returns:
            The transformed 16-byte AES state.
        """
        x = state
        if use_subbytes:
            x = self.subbytes.apply(x)
        if use_shiftrows:
            x = self.shiftrows.apply(x)
        if use_mixcolumns:
            x = self.mixcolumns.apply(x)
        return self.addroundkey.apply(x, round_key)