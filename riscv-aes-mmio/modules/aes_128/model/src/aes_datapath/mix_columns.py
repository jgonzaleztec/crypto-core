"""AES MixColumns stage implementation."""

class MixColumns:
    """Apply MixColumns to AES state data."""

    def xtime(self, a):
        """Multiply one byte by x in GF(2^8) under AES reduction polynomial."""
        return ((a << 1) ^ 0x1B) & 0xFF if (a & 0x80) else (a << 1)

    def mix_column(self, col):
        """Mix a single 4-byte column.

        Args:
            col: Column represented as 4 bytes.

        Returns:
            The mixed 4-byte column.
        """
        a = list(col)
        b = [self.xtime(x) for x in a]

        return bytes([
            b[0] ^ a[3] ^ a[2] ^ b[1] ^ a[1],
            b[1] ^ a[0] ^ a[3] ^ b[2] ^ a[2],
            b[2] ^ a[1] ^ a[0] ^ b[3] ^ a[3],
            b[3] ^ a[2] ^ a[1] ^ b[0] ^ a[0],
        ])

    def apply(self, state: bytes) -> bytes:
        """Apply MixColumns to a full 16-byte AES state.

        Args:
            state: AES state as 16 bytes.

        Returns:
            The transformed 16-byte state.

        Raises:
            AssertionError: If ``state`` is not 16 bytes long.
        """
        assert len(state) == 16
        out = bytearray(16)
        for i in range(0, 16, 4):
            out[i:i+4] = self.mix_column(state[i:i+4])
        return bytes(out)