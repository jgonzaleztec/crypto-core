"""AES AddRoundKey stage implementation."""

class AddRoundKey:
    """Apply the AddRoundKey transformation to a 16-byte AES state."""

    def apply(self, state: bytes, round_key: bytes) -> bytes:
        """XOR the input state with the round key.

        Args:
            state: AES state as 16 bytes.
            round_key: Round key as 16 bytes.

        Returns:
            The transformed 16-byte state.

        Raises:
            AssertionError: If ``state`` or ``round_key`` is not 16 bytes long.
        """
        assert len(state) == 16
        assert len(round_key) == 16
        return bytes(a ^ b for a, b in zip(state, round_key))