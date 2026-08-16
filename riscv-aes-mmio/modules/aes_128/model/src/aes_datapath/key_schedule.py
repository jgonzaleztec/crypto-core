"""AES-128 key expansion logic."""

_RCON = [0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1B, 0x36]


class AES128KeySchedule:
    """Generate round keys for AES-128 encryption."""

    def __init__(self, sbox):
        self._sbox = sbox

    def expand(self, key: bytes):
        words = [int.from_bytes(key[i:i + 4], "big") for i in range(0, 16, 4)]

        for i in range(4, 44):
            temp = words[i - 1]
            if i % 4 == 0:
                temp = self._sub_word(self._rot_word(temp)) ^ (_RCON[(i // 4) - 1] << 24)
            words.append(words[i - 4] ^ temp)

        round_keys = []
        for i in range(0, 44, 4):
            rk = b"".join(words[j].to_bytes(4, "big") for j in range(i, i + 4))
            round_keys.append(rk)
        return round_keys

    def _sub_word(self, word: int) -> int:
        b0 = self._sbox[(word >> 24) & 0xFF]
        b1 = self._sbox[(word >> 16) & 0xFF]
        b2 = self._sbox[(word >> 8) & 0xFF]
        b3 = self._sbox[word & 0xFF]
        return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3

    @staticmethod
    def _rot_word(word: int) -> int:
        return ((word << 8) | (word >> 24)) & 0xFFFFFFFF
