"""Encrypt and decrypt an image with the AES-128 Python model.

This demo uses the AES-128 model already present in the repository to
encrypt the input image block-by-block. The same round keys are then used to
decrypt the ciphertext back to the original image.

Default input:
    repo root / bicho.png

Default outputs:
    repo root / bicho_encrypted.png
    repo root / bicho_decrypted.png

Requirements:
    pip install pillow
"""

from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError as exc:  # pragma: no cover - handled at runtime
    raise SystemExit(
        "Pillow is required. Install it with: py -3 -m pip install pillow"
    ) from exc


SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent
MODEL_ROOT = REPO_ROOT / "modules" / "aes_128" / "model"
MODEL_SRC = MODEL_ROOT / "src"

if str(MODEL_ROOT) not in sys.path:
    sys.path.insert(0, str(MODEL_ROOT))
if str(MODEL_SRC) not in sys.path:
    sys.path.insert(0, str(MODEL_SRC))

from src.aes_datapath.aes_core import AES128Core
from src.aes_datapath.key_schedule import AES128KeySchedule
from src.aes_register_interface.sbox import AES_SBOX


DEFAULT_KEY_HEX = "000102030405060708090a0b0c0d0e0f"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Encrypt and decrypt an image with AES-128."
    )
    parser.add_argument(
        "--input",
        default=str(REPO_ROOT / "bicho.png"),
        help="Input image path (default: repo root/bicho.png)",
    )
    parser.add_argument(
        "--encrypted",
        default=str(REPO_ROOT / "bicho_encrypted.png"),
        help="Output path for the encrypted image preview",
    )
    parser.add_argument(
        "--decrypted",
        default=str(REPO_ROOT / "bicho_decrypted.png"),
        help="Output path for the decrypted image",
    )
    parser.add_argument(
        "--encrypted-raw",
        default=str(REPO_ROOT / "bicho_encrypted.bin"),
        help="Output path for raw encrypted bytes",
    )
    parser.add_argument(
        "--key",
        default=DEFAULT_KEY_HEX,
        help="AES-128 key as 32 hex chars",
    )
    return parser.parse_args()


def build_inv_sbox() -> list[int]:
    inv = [0] * 256
    for idx, value in enumerate(AES_SBOX):
        inv[value] = idx
    return inv


def gf_mul(byte: int, factor: int) -> int:
    result = 0
    a = byte
    b = factor
    while b:
        if b & 1:
            result ^= a
        hi_bit = a & 0x80
        a = (a << 1) & 0xFF
        if hi_bit:
            a ^= 0x1B
        b >>= 1
    return result


def add_round_key(state: bytes, round_key: bytes) -> bytes:
    return bytes(a ^ b for a, b in zip(state, round_key))


def inv_sub_bytes(state: bytes, inv_sbox: list[int]) -> bytes:
    return bytes(inv_sbox[b] for b in state)


def inv_shift_rows(state: bytes) -> bytes:
    s = list(state)
    return bytes([
        s[0],  s[13], s[10], s[7],
        s[4],  s[1],  s[14], s[11],
        s[8],  s[5],  s[2],  s[15],
        s[12], s[9],  s[6],  s[3],
    ])


def inv_mix_columns(state: bytes) -> bytes:
    out = bytearray(16)
    for offset in range(0, 16, 4):
        a0, a1, a2, a3 = state[offset:offset + 4]
        out[offset + 0] = (
            gf_mul(a0, 14) ^ gf_mul(a1, 11) ^ gf_mul(a2, 13) ^ gf_mul(a3, 9)
        )
        out[offset + 1] = (
            gf_mul(a0, 9) ^ gf_mul(a1, 14) ^ gf_mul(a2, 11) ^ gf_mul(a3, 13)
        )
        out[offset + 2] = (
            gf_mul(a0, 13) ^ gf_mul(a1, 9) ^ gf_mul(a2, 14) ^ gf_mul(a3, 11)
        )
        out[offset + 3] = (
            gf_mul(a0, 11) ^ gf_mul(a1, 13) ^ gf_mul(a2, 9) ^ gf_mul(a3, 14)
        )
    return bytes(out)


def decrypt_block(ciphertext: bytes, round_keys: list[bytes], inv_sbox: list[int]) -> bytes:
    state = add_round_key(ciphertext, round_keys[10])

    for round_idx in range(9, 0, -1):
        state = inv_shift_rows(state)
        state = inv_sub_bytes(state, inv_sbox)
        state = add_round_key(state, round_keys[round_idx])
        state = inv_mix_columns(state)

    state = inv_shift_rows(state)
    state = inv_sub_bytes(state, inv_sbox)
    state = add_round_key(state, round_keys[0])
    return state


def pad_rgba_canvas(image: Image.Image) -> tuple[Image.Image, int, int]:
    rgba = image.convert("RGBA")
    width, height = rgba.size
    padded_width = int(math.ceil(width / 4.0) * 4)

    if padded_width == width:
        return rgba, width, height

    canvas = Image.new("RGBA", (padded_width, height), (0, 0, 0, 0))
    canvas.paste(rgba, (0, 0))
    return canvas, width, height


def chunked(data: bytes, size: int):
    for offset in range(0, len(data), size):
        yield data[offset:offset + size]


def main() -> int:
    args = parse_args()

    input_path = Path(args.input)
    encrypted_path = Path(args.encrypted)
    decrypted_path = Path(args.decrypted)
    encrypted_raw_path = Path(args.encrypted_raw)

    if not input_path.exists():
        raise FileNotFoundError(f"Input image not found: {input_path}")

    key_bytes = bytes.fromhex(args.key)
    if len(key_bytes) != 16:
        raise ValueError("AES-128 key must be exactly 16 bytes / 32 hex chars")

    image = Image.open(input_path)
    canvas, original_width, original_height = pad_rgba_canvas(image)
    plaintext = canvas.tobytes()

    if len(plaintext) % 16 != 0:
        raise AssertionError("Image byte stream must be a multiple of 16 bytes")

    core = AES128Core(list(AES_SBOX))
    inv_sbox = build_inv_sbox()

    key_schedule = AES128KeySchedule(list(AES_SBOX))
    round_keys = key_schedule.expand(key_bytes)

    encrypted_blocks = [core.encrypt_block(block, key_bytes) for block in chunked(plaintext, 16)]
    ciphertext = b"".join(encrypted_blocks)

    encrypted_raw_path.write_bytes(ciphertext)

    encrypted_image = Image.frombytes("RGBA", canvas.size, ciphertext)
    encrypted_image.save(encrypted_path)

    decrypted_blocks = [decrypt_block(block, round_keys, inv_sbox) for block in chunked(ciphertext, 16)]
    decrypted_bytes = b"".join(decrypted_blocks)
    decrypted_canvas = Image.frombytes("RGBA", canvas.size, decrypted_bytes)
    decrypted_image = decrypted_canvas.crop((0, 0, original_width, original_height))
    decrypted_image.save(decrypted_path)

    if decrypted_bytes != plaintext:
        raise AssertionError("Round-trip image verification failed")

    print("AES image demo completed successfully.")
    print(f"  input      : {input_path}")
    print(f"  encrypted  : {encrypted_path}")
    print(f"  decrypted  : {decrypted_path}")
    print(f"  raw cipher  : {encrypted_raw_path}")
    print(f"  size       : {original_width} x {original_height} (padded canvas: {canvas.size[0]} x {canvas.size[1]})")
    print(f"  blocks     : {len(ciphertext) // 16}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())