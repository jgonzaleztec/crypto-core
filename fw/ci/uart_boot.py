#!/usr/bin/env python3
"""Drives the UART boot test: runs the simulator with the bootloader and feeds
the payload through its stdin (UART0) following the bootloader protocol.

Unlike fw/bootloader/send_payload.py it doesn't wait a fixed time: it watches
the UART output and answers the bootloader's acks:
  '1' (ready)    -> sync byte 0xAA
  '1' (sync ok)  -> size (4 bytes, little endian) + payload
The bootloader's third '1' (payload received) is usually not seen: the payload
ends the simulation before the UART finishes sending it. PASS comes from the
simulator's exit code, i.e. the payload writing tohost = 1.

The simulated UART is slow (tens of thousands of cycles per byte), so this test
takes several minutes; keep the payload small.

Usage: uart_boot.py <simulator> <bootloader.elf> <payload.bin> [max_cycles]
"""
import struct
import subprocess
import sys
import time

sim, boot_elf, payload_bin = sys.argv[1:4]
max_cycles = sys.argv[4] if len(sys.argv) > 4 else "20000000"
payload = open(payload_bin, "rb").read()
t0 = time.time()


def log(msg):
    print(f"\n[uart_boot {time.time() - t0:5.0f} s] {msg}", flush=True)


proc = subprocess.Popen(
    [sim, "+permissive", f"+max-cycles={max_cycles}", "+permissive-off", boot_elf],
    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0)

# Until the payload is sent, every byte on stdout comes from the UART: the
# simulator's own messages are printf-buffered and only appear when it exits.
acks = 0
while acks < 2:
    b = proc.stdout.read(1)
    if not b:
        break
    sys.stdout.buffer.write(b)
    sys.stdout.flush()
    if b == b"1":
        acks += 1
        if acks == 1:
            log("bootloader ready, sending sync byte")
            proc.stdin.write(b"\xAA")
        else:
            log(f"sync ok, sending {len(payload)} payload bytes")
            proc.stdin.write(struct.pack("<I", len(payload)) + payload)
        proc.stdin.flush()
    elif b == b"0" and acks == 1:
        log("bootloader rejected the sync byte")

rest = proc.stdout.read()
sys.stdout.buffer.write(rest)
sys.stdout.flush()
rc = proc.wait()
if acks < 2:
    log(f"only {acks} of 2 bootloader acks seen before the simulator exited")
    sys.exit(rc or 1)
log("payload ran and ended the simulation" if rc == 0 else f"simulator exit code {rc}")
sys.exit(rc)
