"""AES ShiftRows stage implementation."""

class ShiftRows:
    """Apply cyclic left shifts to AES state rows."""

    def apply(self, state: bytes) -> bytes:
        """Shift rows of a 16-byte AES state.

        The state uses the same byte ordering as the rest of this project.

        Args:
            state: AES state as 16 bytes.

        Returns:
            The 16-byte state after row shifts.

        Raises:
            AssertionError: If ``state`` is not 16 bytes long.
        """
        assert len(state) == 16
        s = list(state)

        return bytes([
            s[0],  s[5],  s[10], s[15],
            s[4],  s[9],  s[14], s[3],
            s[8],  s[13], s[2],  s[7],
            s[12], s[1],  s[6],  s[11],
        ])                       