#!/usr/bin/env python3
import sys
import struct
import subprocess
import os
import time

elf_file = sys.argv[1]

# Convertir ELF a binario
subprocess.run(
    ['riscv64-unknown-elf-objcopy', '-O', 'binary', elf_file, '/tmp/payload.bin'],
    capture_output=True
)

with open('/tmp/payload.bin', 'rb') as f:
    payload = f.read()

size = len(payload)
sys.stderr.write(f"Payload: {size} bytes\n")

# Escribir todo con delay inicial grande
# El bootloader tarda en arrancar
time.sleep(5)

sys.stdout.buffer.write(bytes([0xAA]))
sys.stdout.buffer.flush()
time.sleep(0.1)

sys.stdout.buffer.write(struct.pack('<I', size))
sys.stdout.buffer.flush()
time.sleep(0.1)

sys.stdout.buffer.write(payload)
sys.stdout.buffer.flush()

sys.stderr.write("Enviado!\n")
