"""AES-128 encryption core wrapper over datapath primitives."""

from .aes_datapath import AESDatapath
from .key_schedule import AES128KeySchedule


class AES128Core:
    """Run one full AES-128 block encryption."""

    def __init__(self, sbox):
        self._dp = AESDatapath(sbox)
        self._key_schedule = AES128KeySchedule(sbox)

    def encrypt_block(self, plaintext: bytes, key: bytes) -> bytes:
        if len(plaintext) != 16 or len(key) != 16:
            raise ValueError("AES-128 requires 16-byte plaintext and key")

        round_keys = self._key_schedule.expand(key)

        state = self._dp.apply(
            plaintext,
            round_keys[0],
            use_subbytes=False,
            use_shiftrows=False,
            use_mixcolumns=False,
        )

        for round_idx in range(1, 10):
            state = self._dp.apply(
                state,
                round_keys[round_idx],
                use_subbytes=True,
                use_shiftrows=True,
                use_mixcolumns=True,
            )

        return self._dp.apply(
            state,
            round_keys[10],
            use_subbytes=True,
            use_shiftrows=True,
            use_mixcolumns=False,
        )
