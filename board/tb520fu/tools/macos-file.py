#!/usr/bin/env python3
"""Finds where a file of the Linux btrfs partition lies on the UFS, proves it, and writes the file map for the macOS kernel.

usage (tablet, as root):
  macos-file.py test  DIR IMAGE   make DIR/macos-test.bin (64 MiB of test data), map it, put map and test arguments into IMAGE
  macos-file.py check FILE        only show and prove the position of FILE
The macOS kernel (package/, patches/ufs/0014) reads the file at these positions and cannot write to the UFS.

The position comes from the kernel's extent list (FIEMAP) and the btrfs chunk tree. It is then proven: every mapped block is read
from the raw disk at that position and the SHA-256 must equal the SHA-256 of the file. Nothing is written to a partition directly:
the test file is made as an ordinary file, everything else is read only.
"""
import ctypes, fcntl, hashlib, importlib.util, os, re, struct, subprocess, sys
from pathlib import Path

BLOCK, MAX_EXTENTS, MAGIC, TEST_BYTES = 4096, 512, 0x46303235, 64 << 20
FIEMAP, TREE_SEARCH, GETFLAGS, SETFLAGS = 0xC020660B, 0xD0009411, 0x80086601, 0x40086602
NOCOW = 0x00800000
BAD = {0x2: 'unknown position', 0x4: 'not written yet', 0x8: 'compressed', 0x80: 'encrypted', 0x100: 'not aligned', 0x200: 'inline',
       0x400: 'tail packed', 0x800: 'preallocated, never written'}


def die(text): sys.exit('STOP: ' + text)


def extents(fd):
    """[(file offset, btrfs logical address, length)]"""
    out, start = [], 0
    while True:
        buf = bytearray(32 + 56 * 128)
        struct.pack_into('<QQIIII', buf, 0, start, 2**64 - 1 - start, 1, 0, 128, 0)
        fcntl.ioctl(fd, FIEMAP, buf)
        count = struct.unpack_from('<I', buf, 20)[0]
        if not count: return out
        for i in range(count):
            logical, physical, length, _, _, flags = struct.unpack_from('<QQQQQI', buf, 32 + 56 * i)
            for bit, name in BAD.items():
                if flags & bit: die(f'part of the file is {name}')
            out.append((logical, physical, length)); start = logical + length
            if flags & 1: return out


def parse_chunks(buf, items):
    """btrfs chunk items of a TREE_SEARCH result: [(logical, length, devid, physical)], last offset."""
    out, at, last = [], 104, 0
    for _ in range(items):
        _, _, offset, kind, size = struct.unpack_from('<QQQII', buf, at); at += 32
        if kind == 228:
            length, _, _, flags = struct.unpack_from('<QQQQ', buf, at)
            stripes = struct.unpack_from('<H', buf, at + 44)[0]
            if flags & 1:                                        # data chunks only
                if stripes != 1 or flags & 0x7f8: die('btrfs data is not stored as "single" on one device')
                devid, physical = struct.unpack_from('<QQ', buf, at + 48)
                out.append((offset, length, devid, physical))
        at += size; last = offset
    return out, last


def chunks(fd):
    out, start = [], 0
    while True:
        buf = bytearray(4096)
        # tree 3 (chunk tree), object 256, type CHUNK_ITEM, offsets from start
        struct.pack_into('<QQQQQQQIII', buf, 0, 3, 256, 256, start, 2**64 - 1, 0, 2**64 - 1, 228, 228, 64)
        fcntl.ioctl(fd, TREE_SEARCH, buf)
        items = struct.unpack_from('<I', buf, 64)[0]
        if not items: return out
        part, last = parse_chunks(buf, items)
        out += part; start = last + 1


def locate(ext, chk):
    """[(partition byte offset, length)] in file order; neighbours joined."""
    out = []
    for _, logical, length in ext:
        while length:
            hit = [c for c in chk if c[0] <= logical < c[0] + c[1]]
            if len(hit) != 1: die(f'btrfs address {logical:#x} is in {len(hit)} chunks')
            first, size, devid, physical = hit[0]
            if devid != 1: die('the file is not on the first btrfs device')
            run = min(length, first + size - logical); real = physical + logical - first
            if out and out[-1][0] + out[-1][1] == real: out[-1][1] += run
            else: out.append([real, run])
            logical += run; length -= run
    return out


def blocks(ext, size):
    """The extents must cover the file from 0 without a hole."""
    at = 0
    for offset, _, length in ext:
        if offset != at: die('the file has a hole')
        at += length
    if at < size: die('the end of the file has no blocks')
    return at


def partition(path):
    mount = subprocess.run(['findmnt', '-no', 'SOURCE,FSTYPE', '-T', path], capture_output=True, text=True, check=True).stdout.split()
    if mount[1] != 'btrfs': die(f'{path} is on {mount[1]}, not btrfs')
    part = Path('/sys/class/block', os.path.basename(os.path.realpath(mount[0].split('[')[0])))
    disk = part.resolve().parent
    if not (part / 'partition').exists(): die('btrfs is not on a partition')
    if int((disk / 'queue/logical_block_size').read_text()) != BLOCK: die('the disk does not have 4096-byte blocks')
    lun = os.path.basename(os.path.realpath(disk / 'device'))
    if not lun.endswith(':0:0:0'): die(f'the disk is {lun}, not UFS LUN 0')
    start, size = int((part / 'start').read_text()) * 512, int((part / 'size').read_text()) * 512
    if start % BLOCK or size % BLOCK: die('the partition is not aligned to 4096 bytes')
    return '/dev/' + disk.name, start, size


def digest(path, pieces):
    h = hashlib.sha256()
    fd = os.open(path, os.O_RDONLY)
    try:
        for offset, length in pieces:
            while length:
                data = os.pread(fd, min(length, 8 << 20), offset)
                if not data: die(f'{path} ended early')
                h.update(data); offset += len(data); length -= len(data)
    finally: os.close(fd)
    return h.digest()


def make_map(path):
    size = os.path.getsize(path)
    if not size or size % BLOCK: die('the file size must be a multiple of 4096')
    fd = os.open(path, os.O_RDONLY)
    try:
        os.fsync(fd); os.sync()
        ext = extents(fd); chk = chunks(fd)
    finally: os.close(fd)
    if blocks(ext, size) != size: die('the file has blocks after its end')
    disk, start, length = partition(path)
    real = [(start + at, run) for at, run in locate(ext, chk)]
    if len(real) > MAX_EXTENTS: die(f'the file is in {len(real)} pieces, more than {MAX_EXTENTS}')
    for at, run in real:
        if at % BLOCK or run % BLOCK or at < start or at + run > start + length: die('a piece is outside the Linux partition')
    subprocess.run(['blockdev', '--flushbufs', disk], check=True)
    want = digest(path, [(0, size)])
    if digest(disk, real) != want: die('the raw disk does not hold the file at the computed position')
    print(f'{path}: {size >> 20} MiB in {len(real)} piece(s) on {disk}, position proven, sha256 {want.hex()[:16]}')
    data = struct.pack('<6I', MAGIC, 1, len(real), size // BLOCK, start // BLOCK, (start + length) // BLOCK - 1) + want
    return data + b''.join(struct.pack('<II', at // BLOCK, run // BLOCK) for at, run in real)


def create_test(path):
    if os.path.exists(path):
        print(f'{path} exists, using it'); return
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_RDWR, 0o600)
    flags = bytearray(8); fcntl.ioctl(fd, GETFLAGS, flags)
    fcntl.ioctl(fd, SETFLAGS, struct.pack('<Q', struct.unpack('<Q', flags)[0] | NOCOW))    # keeps the blocks where they are
    with os.fdopen(fd, 'wb') as f:
        for i in range(TEST_BYTES >> 20): f.write(hashlib.shake_256(b'tb520fu %d' % i).digest(1 << 20))
        f.flush(); os.fsync(f.fileno())
    print('made', path)


def test_image(image, data):
    spec = importlib.util.spec_from_file_location('image', Path(__file__).with_name('update-macos-image.py'))
    up = importlib.util.module_from_spec(spec); spec.loader.exec_module(up)
    up.set_file_map(image, data, ['native-source-storage=1', 'native-ufs-root=1', 'tb520fu-file-test=1'])


def main():
    if len(sys.argv) == 3 and sys.argv[1] == 'check': make_map(sys.argv[2])
    elif len(sys.argv) == 4 and sys.argv[1] == 'test':
        path = os.path.join(sys.argv[2], 'macos-test.bin')
        create_test(path); test_image(sys.argv[3], make_map(path))
    else: sys.exit(__doc__)


if __name__ == '__main__':
    main()
