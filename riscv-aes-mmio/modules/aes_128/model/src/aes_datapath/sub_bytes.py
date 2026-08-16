"""AES SubBytes stage implementation."""

class SubBytes:
    """Apply S-box substitution byte-by-byte on a 16-byte AES state."""

    def __init__(self, sbox):
        """Store the substitution table used for byte transformation.

        Args:
            sbox: Sequence of 256 integers representing the AES S-box.
        """
        self.sbox = sbox

    def apply(self, state: bytes) -> bytes:
        """Apply S-box substitution to each byte in the state.

        Args:
            state: AES state as 16 bytes.

        Returns:
            The substituted 16-byte state.

        Raises:
            AssertionError: If ``state`` is not 16 bytes long.
        """
        assert len(state) == 16
        return bytes(self.sbox[b] for b in state)