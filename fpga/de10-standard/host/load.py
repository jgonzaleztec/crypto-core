#!/usr/bin/env python3
"""load.py -- load a program into the DE10-Standard SoC through the UART loader.

Usage: host/load.py build/<program>.elf [--window N] [--quit-after SECS]

Talks to sw/loader/loader.c over the JTAG UART, sends the program in
CRC-checked 64-byte frames (protocol in loader.c and docs/HSM_POC.md, 6.2),
starts it, and then prints its output.

The JTAG UART is reached through Quartus' libjtag_atlantic (the library
behind juart-terminal), called with ctypes: about 9 KB/s, close to the
115200-baud UART. Going through `juart-terminal` instead (--juart, also the
fallback if the library cannot be loaded) is limited to about 1 KB/s by
juart-terminal itself.
Exits when the program returns to the loader (with the program's return
value as exit status), after --quit-after seconds, or on Ctrl-C.

The program must be built with scripts/build-payload.sh (linked at the APP
region, 0x8000_1000). Only the standard library is needed: the ELF is parsed
here. Requires the Quartus environment (`source scripts/env.sh`, which also
sets the JTAG clock to 6 MHz); JTAG_CABLE/JTAG_DEVICE select the board.
"""
import argparse
import ctypes
import os
import re
import struct
import subprocess
import sys
import threading
import time
import zlib

ACK, NAK = 0x06, 0x15
SEQ_LOAD, SEQ_GO = 0xFFFF, 0xFEFE
FRAME = 64
APP_BASE = 0x80001000                   # APP region in sw/memory.ld
MIN_RATE = 1000                         # bytes/s, for resend deadlines
RETURNED = re.compile(rb"\[loader\] program returned (-?\d+)\r")


class LoadError(RuntimeError):
    pass


def elf_image(path):
    """Contiguous image of the ELF's PT_LOAD segments, from APP_BASE to the end
    of the initialized data (.bss is cleared by sw/payload/crt0.S)."""
    data = open(path, "rb").read()
    if data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise LoadError(f"{path}: not a 64-bit little-endian ELF")
    phoff, = struct.unpack_from("<Q", data, 0x20)
    phentsize, phnum = struct.unpack_from("<HH", data, 0x36)
    segs = []
    for i in range(phnum):
        p_type, _, p_offset, p_vaddr, _, p_filesz, _, _ = \
            struct.unpack_from("<IIQQQQQQ", data, phoff + i * phentsize)
        if p_type == 1 and p_filesz:                 # PT_LOAD with contents
            segs.append((p_vaddr, data[p_offset:p_offset + p_filesz]))
    if not segs:
        raise LoadError(f"{path}: no loadable segments")
    base = min(v for v, _ in segs)
    if base != APP_BASE:
        raise LoadError(f"{path}: starts at 0x{base:x}, not 0x{APP_BASE:x}; "
                        "build it with scripts/build-payload.sh")
    image = bytearray(max(v + len(b) for v, b in segs) - base)
    for v, b in segs:
        image[v - base:v - base + len(b)] = b
    return bytes(image)


class Link:
    """Byte stream to the JTAG UART; a thread collects what the board sends
    into `rx` (guarded by `cond`). Subclasses provide _read() and write()."""

    def __init__(self):
        self.rx = bytearray()
        self.cond = threading.Condition()
        self.closed = False
        threading.Thread(target=self._reader, daemon=True).start()

    def _reader(self):
        while True:
            try:
                chunk = self._read()
            except Exception as e:           # report it, do not hang the loader
                print(f"ERROR: JTAG UART read failed: {e}", file=sys.stderr)
                chunk = None
            with self.cond:
                if chunk is None:
                    self.closed = True
                elif chunk:
                    self.rx.extend(chunk)
                self.cond.notify_all()
            if chunk is None:
                return


class AtlanticLink(Link):
    """libjtag_atlantic through ctypes. Its functions are C++ (mangled
    names); they have kept these signatures for many Quartus releases."""

    def __init__(self, cable, device):
        libdir = os.path.join(os.environ.get("ALTERA_ROOT", ""), "quartus", "linux64")
        try:
            ctypes.CDLL(os.path.join(libdir, "libjtag_client.so"), mode=ctypes.RTLD_GLOBAL)
            lib = ctypes.CDLL(os.path.join(libdir, "libjtag_atlantic.so"))
        except OSError as e:
            raise LoadError(f"cannot load libjtag_atlantic ({e}); source scripts/env.sh")
        vp, cp, u = ctypes.c_void_p, ctypes.c_char_p, ctypes.c_uint

        def fn(name, res, *args):
            f = getattr(lib, name)
            f.restype, f.argtypes = res, list(args)
            return f
        self._open = fn("_Z17jtagatlantic_openPKciiS0_", vp, cp, ctypes.c_int, ctypes.c_int, cp)
        self._rd = fn("_Z17jtagatlantic_readP12JTAGATLANTICPcj", ctypes.c_int, vp, cp, u)
        self._wr = fn("_Z18jtagatlantic_writeP12JTAGATLANTICPKcj", ctypes.c_int, vp, cp, u)
        self._close = fn("_Z18jtagatlantic_closeP12JTAGATLANTIC", None, vp)
        self.h = self._open(cable.encode(), int(device), 0, b"load.py")
        if not self.h:
            raise LoadError(f"cannot open the JTAG UART on cable {cable}, device {device} "
                            "(is another terminal connected?)")
        self._buf = ctypes.create_string_buffer(4096)
        self._lock = threading.Lock()
        super().__init__()

    def _read(self):
        with self._lock:
            if not self.h:
                return None
            n = self._rd(self.h, self._buf, len(self._buf))
        if n < 0:
            return None
        if n == 0:
            time.sleep(0.001)
            return b""
        return self._buf.raw[:n]

    def write(self, data):
        while data:
            with self._lock:
                n = self._wr(self.h, data, len(data))
            if n < 0:
                raise LoadError("JTAG UART write failed")
            data = data[n:]
            if data:
                time.sleep(0.001)
        # No jtagatlantic_flush() here: it blocks until the next jtagd poll
        # (~100 ms), which would serialize the frames of a window.

    def close(self):
        with self._lock:
            if self.h:
                self._close(self.h)
                self.h = None


class JuartLink(Link):
    """juart-terminal as a subprocess (slower; needs no library)."""

    def __init__(self, cable, device):
        cmd = ["juart-terminal", "-c", cable, "-d", device, "-i", "0",
               "--quiet", "--no-quit-on-ctrl-d"]
        try:
            self.proc = subprocess.Popen(cmd, stdin=subprocess.PIPE,
                                         stdout=subprocess.PIPE, bufsize=0)
        except FileNotFoundError:
            raise LoadError("juart-terminal not found: source scripts/env.sh first")
        super().__init__()

    def _read(self):
        return os.read(self.proc.stdout.fileno(), 4096) or None

    def write(self, data):
        self.proc.stdin.write(data)
        self.proc.stdin.flush()

    def close(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(2)
            except subprocess.TimeoutExpired:
                self.proc.kill()


def open_link(cable, device, juart):
    if not juart:
        try:
            return AtlanticLink(cable, device)
        except LoadError as e:
            if "cannot open" in str(e):
                raise
            print(f">> {e}; using juart-terminal (slower)", file=sys.stderr)
    return JuartLink(cable, device)


class Loader:
    def __init__(self, link, verbose=False):
        self.link = link
        self.pos = 0                 # next byte of link.rx to scan for replies
        self.go_end = None           # link.rx offset right after the ACK of 'G'
        self.verbose = verbose

    def replies(self, timeout):
        """Waits up to `timeout` for new bytes; returns the (code, seq) replies
        found in them. Other bytes (loader text) are skipped."""
        out = []
        with self.link.cond:
            if len(self.link.rx) - self.pos < 3:
                self.link.cond.wait(timeout)
            if self.link.closed:
                raise LoadError("the JTAG UART link closed (is the cable in use?)")
            rx = self.link.rx
            while len(rx) - self.pos >= 3:
                if rx[self.pos] in (ACK, NAK):
                    code, seq = rx[self.pos], rx[self.pos + 1] | rx[self.pos + 2] << 8
                    out.append((code, seq))
                    self.pos += 3
                    if seq == SEQ_GO and code == ACK:
                        self.go_end = self.pos   # the program's output follows
                        break
                else:
                    self.pos += 1
        return out

    def command(self, msg, seq, timeout, tries, what):
        """Sends a control message until it gets ACK/NAK for `seq`."""
        for _ in range(tries):
            self.link.write(msg)
            deadline = time.monotonic() + timeout
            while time.monotonic() < deadline:
                for code, s in self.replies(deadline - time.monotonic()):
                    if s == seq:
                        return code == ACK
        raise LoadError(f"no answer to {what} from the loader. Is the board "
                        "running it? Press KEY[0] (reset) and try again.")

    def load(self, image, window, frame_timeout):
        size, crc = len(image), zlib.crc32(image)
        if not self.command(b"L" + struct.pack("<II", size, crc), SEQ_LOAD, 1.0, 10, "'L'"):
            raise LoadError(f"the loader refused a {size}-byte program (too large)")

        nframes = (size + FRAME - 1) // FRAME
        frames = []
        for seq in range(nframes):
            chunk = image[seq * FRAME:(seq + 1) * FRAME]
            body = struct.pack("<HB", seq, len(chunk)) + chunk
            frames.append(b"F" + body + struct.pack("<I", zlib.crc32(body)))

        # A frame may wait behind every byte already in flight: its deadline
        # grows with the bytes queued ahead of it (MIN_RATE is well below
        # the link's real rate), or the host would resend frames that are
        # still on their way and congest the link further.
        pending = {}                 # seq -> deadline

        def send(seq):
            ahead = len(pending) * len(frames[0])
            self.link.write(frames[seq])
            pending[seq] = time.monotonic() + frame_timeout + ahead / MIN_RATE

        next_seq, done, resent, shown = 0, 0, 0, -1
        t0 = time.monotonic()
        while done < nframes:
            while next_seq < nframes and len(pending) < window:
                send(next_seq)
                next_seq += 1
            for code, seq in self.replies(0.05):
                if seq not in pending:
                    continue         # late reply to a frame already acknowledged
                if code == ACK:
                    del pending[seq]
                    done += 1
                else:
                    del pending[seq]
                    send(seq)
                    resent += 1
            now = time.monotonic()
            for seq, deadline in list(pending.items()):
                if now > deadline:
                    if resent > 10 * nframes + 100:
                        raise LoadError("too many resends; check the JTAG clock (6 MHz)")
                    del pending[seq]
                    send(seq)
                    resent += 1
            if self.verbose and done != shown:
                shown = done
                print(f"\r>> {done}/{nframes} frames", end="", file=sys.stderr, flush=True)
        dt = time.monotonic() - t0
        if self.verbose:
            print(file=sys.stderr)
        print(f">> {size} bytes in {dt:.1f} s ({size / dt / 1024:.1f} KB/s), "
              f"{resent} frames resent", file=sys.stderr)

        if not self.command(b"G", SEQ_GO, 1.0, 3, "'G'"):
            raise LoadError("image CRC mismatch on the board; load again")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("elf", help="program built with scripts/build-payload.sh")
    ap.add_argument("--window", type=int, default=8,
                    help="frames in flight (default 8; 1 = stop-and-wait)")
    ap.add_argument("--frame-timeout", type=float, default=0.5,
                    help="seconds before a frame is resent (default 0.5)")
    ap.add_argument("--quit-after", type=float, default=None,
                    help="stop printing the program's output after SECS")
    ap.add_argument("--juart", action="store_true",
                    help="go through juart-terminal instead of libjtag_atlantic (slower)")
    ap.add_argument("-v", "--verbose", action="store_true", help="show progress")
    args = ap.parse_args()

    try:
        image = elf_image(args.elf)
    except (OSError, LoadError) as e:
        sys.exit(f"ERROR: {e}")
    status = 0
    link = None
    try:
        link = open_link(os.environ.get("JTAG_CABLE", "1"),
                         os.environ.get("JTAG_DEVICE", "2"), args.juart)
        loader = Loader(link, args.verbose)
        loader.load(image, max(1, args.window), args.frame_timeout)
        print(">> running", file=sys.stderr)

        # Print the program's output until it returns to the loader.
        pos = loader.go_end
        deadline = None if args.quit_after is None else time.monotonic() + args.quit_after
        while deadline is None or time.monotonic() < deadline:
            with link.cond:
                link.cond.wait(0.1)
                new = bytes(link.rx[pos:])
                closed = link.closed
            if new:
                with link.cond:
                    m = RETURNED.search(link.rx, loader.go_end)
                if m:                        # stop after the loader's line
                    new = new[:max(0, m.end() - pos)] + b"\n"
                sys.stdout.buffer.write(new)
                sys.stdout.buffer.flush()
                pos += len(new)
            with link.cond:
                m = RETURNED.search(link.rx, loader.go_end)
            if m:
                status = int(m.group(1)) & 0xFF
                break
            if closed:
                raise LoadError("the JTAG UART link closed")
    except LoadError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        status = 1
    except KeyboardInterrupt:
        status = 130
    finally:
        if link:
            link.close()
    sys.exit(status)


if __name__ == "__main__":
    main()
