#!/usr/bin/env python3
"""Saves the partition tables and every partition smaller than 1 GiB of the internal storage into one file. Run on the tablet, in Linux:

  sudo python3 backup-small.py OUT.tar.gz

These partitions hold data unique to this tablet (calibration, radio, keys) that no ROM contains. Opens the disks for reading only,
then reads OUT back and compares every part. Super, userdata and linux are not included.
Keep the file private: never upload it to a public place.
"""
import hashlib, io, json, os, struct, sys, tarfile, time, zlib
from pathlib import Path

SEC, LIMIT = 4096, 2**30


class Part(io.RawIOBase):
    """Exactly one partition of an open disk, hashed while it is read."""
    def __init__(self, fd, at, size): self.fd, self.at, self.left, self.sha = fd, at, size, hashlib.sha256()
    def readable(self): return True
    def read(self, n=-1):
        n = self.left if n is None or n < 0 else min(n, self.left)
        out = bytearray()
        while n:
            d = os.pread(self.fd, min(n, 1 << 20), self.at)
            if not d: raise OSError('disk ended early')
            out += d; self.at += len(d); self.left -= len(d); n -= len(d)
        self.sha.update(out)
        return bytes(out)


def table(fd):
    h = os.pread(fd, SEC, SEC)
    assert h[:8] == b'EFI PART', 'no partition table'
    size, crc = struct.unpack_from('<II', h, 12)
    first, last = struct.unpack_from('<QQ', h, 40)
    ent, n, esz, ecrc = struct.unpack_from('<QIII', h, 72)
    arr = os.pread(fd, n * esz, ent * SEC)
    assert zlib.crc32(h[:16] + bytes(4) + h[20:size]) == crc and zlib.crc32(arr) == ecrc, 'partition table damaged'
    parts = []
    for i in range(n):
        e = arr[i * esz:(i + 1) * esz]
        if e[:16] != bytes(16):
            a, z = struct.unpack_from('<QQ', e, 32)
            parts.append((i + 1, e[56:128].decode('utf-16-le').split('\0')[0], a * SEC, (z - a + 1) * SEC))
    return first * SEC, (last + 1) * SEC, parts


def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    out, disks = Path(sys.argv[1]), sys.argv[2:] or sorted(str(p) for p in Path('/dev').glob('sd?'))
    if out.exists(): sys.exit(f'{out} exists already')
    os.umask(0o077); os.sync()
    record = {}
    with tarfile.open(out, 'w:gz', compresslevel=1) as tar:
        def add(name, fd, at, size):
            p = Part(fd, at, size); info = tarfile.TarInfo(name); info.size = size; info.mtime = int(time.time()); info.mode = 0o600
            tar.addfile(info, p); record[name] = p.sha.hexdigest()
        for d in disks:
            fd = os.open(d, os.O_RDONLY)
            try:
                size, base = os.lseek(fd, 0, os.SEEK_END), Path(d).name
                head, tail, parts = table(fd)
                add(f'{base}/table-start.bin', fd, 0, head); add(f'{base}/table-end.bin', fd, tail, size - tail)
                small = [p for p in parts if p[3] < LIMIT]
                for i, name, at, length in small: add(f'{base}/{i:02}-{"".join(c if c.isalnum() or c in "_-" else "_" for c in name)}.img', fd, at, length)
                print(f'{d}: tables and {len(small)} of {len(parts)} partitions', flush=True)
            finally: os.close(fd)
        text = json.dumps(record, indent=1).encode(); info = tarfile.TarInfo('sha256.json'); info.size = len(text); tar.addfile(info, io.BytesIO(text))
    print('reading the file back...', flush=True)
    seen = 0
    with tarfile.open(out, 'r:gz') as tar:
        for m in tar:
            if m.name == 'sha256.json': continue
            h, f = hashlib.sha256(), tar.extractfile(m)
            while d := f.read(1 << 20): h.update(d)
            if h.hexdigest() != record[m.name]: sys.exit(f'BAD: {m.name} differs, delete this file and try again')
            seen += 1
    if seen != len(record): sys.exit('BAD: parts are missing')
    if 'SUDO_UID' in os.environ: os.chown(out, int(os.environ['SUDO_UID']), int(os.environ['SUDO_GID']))
    print(f'OK: {seen} parts verified, {out} {out.stat().st_size / 2**30:.2f} GiB')


if __name__ == '__main__': main()
