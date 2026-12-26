#!/usr/bin/env python3
"""On-screen boot trace and panic text for the macOS kernel inside a disk image made by make-macos-disk.sh.

make  (VPS)     Finds the calls that XNU's first boot functions make, sends each one through a small stub that prints the name of the
                called function, and shows the text of panic(). The kernel is not rebuilt. Only changed bytes are stored in OUT.
apply (tablet)  Checks the old bytes, writes the new ones and puts the drawing code behind the end of the disk image, where U-Boot
                loads it together with the image. --undo restores the kernel bytes.
sym   (VPS)     Names for addresses from a photo.

The drawing code runs from the image's own RAM area (reserved in the UEFI memory map, so XNU does not use it) through page tables of
its own. Each stub switches TTBR0 to them and back. Needs clang, ld.lld, llvm-objcopy, llvm-nm and mtools on the VPS.

usage: trace-macos-kernel.py make IMAGE OUT [--framework ~/tb/UniXNU]
       sudo trace-macos-kernel.py apply IMAGE OUT [--undo]
       trace-macos-kernel.py sym IMAGE ADDRESS...
"""
import argparse
import bisect
import gzip
import json
import mmap
import os
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
NAME = '::/EFI/UniXNU/Payloads/kernel.macho'
IMAGE_PA = 0x900000000                 # uboot-uefi/tb520fu-uefi.env: winpe_addr
IMAGE_MAX = 0x60000000
MB2 = 0x200000
BLOB_SIZE = 2 * MB2                    # 2 MiB read-only code and tables, 2 MiB state
TABLE_AT, PAGES_AT = 0x100000, 0x1F0000
# arm_vm_init is left out: it already works, and it makes hundreds of calls with preemption off.
FUNCTIONS = ['_arm_init', '_PE_init_platform', '_machine_startup', '_kernel_bootstrap', '_kernel_bootstrap_thread']
PANIC, PANIC_VA_LIST = 0xFFF0, 0xFFF1
TCR_LOW = 0x3519                       # T0SZ 25, 4 KiB, inner shareable, write-back, walks on


def run(*command, **kw):
    return subprocess.run([str(c) for c in command], check=True, stdout=subprocess.PIPE, text=True, **kw).stdout


def load_kernel(image):
    return subprocess.run(['mtype', '-i', f'{image}@@1M', NAME], stdout=subprocess.PIPE,
                          env=dict(os.environ, MTOOLS_SKIP_CHECK='1'), check=True).stdout


class Kernel:
    def __init__(self, data, tmp):
        self.data = bytearray(data)
        path = Path(tmp) / 'kernel.macho'
        path.write_bytes(data)
        self.segments, self.entry, at = [], None, 32
        assert struct.unpack_from('<I', data)[0] == 0xFEEDFACF, 'not a 64-bit Mach-O'
        for _ in range(struct.unpack_from('<I', data, 16)[0]):
            cmd, size = struct.unpack_from('<II', data, at)
            if cmd == 0x19:
                va, _, off, length = struct.unpack_from('<QQQQ', data, at + 24)
                if length: self.segments.append((va, off, length))
            elif cmd == 5:
                self.entry = struct.unpack_from('<Q', data, at + 16 + 32 * 8)[0]
            at += size
        self.by_va = {}
        for line in run('llvm-nm', '-n', path).splitlines():
            p = line.split()
            if len(p) == 3:
                try: va = int(p[0], 16)
                except ValueError: continue
                self.by_va.setdefault(va, p[2])
        self.vas = sorted(self.by_va)
        self.by_name = {}
        for va in self.vas: self.by_name.setdefault(self.by_va[va], va)

    def offset(self, va):
        for base, off, length in self.segments:
            if base <= va < base + length: return off + va - base
        raise SystemExit(f'{va:#x} is not in the kernel file')

    def word(self, va): return struct.unpack_from('<I', self.data, self.offset(va))[0]

    def write(self, va, blob):
        at = self.offset(va)
        self.data[at:at + len(blob)] = blob

    def end(self, va): return self.vas[bisect.bisect_right(self.vas, va)]

    def name(self, va):
        i = bisect.bisect_right(self.vas, va) - 1
        return '?' if i < 0 else self.by_va[self.vas[i]] + (f'+{va - self.vas[i]:#x}' if va != self.vas[i] else '')


def branch(src, dst, link=False):
    delta = (dst - src) // 4
    assert (dst - src) % 4 == 0 and -(1 << 25) <= delta < (1 << 25), 'branch out of range'
    return struct.pack('<I', (0x94000000 if link else 0x14000000) | delta & 0x3FFFFFF)


def mov64(reg, value):
    out = [f'movz {reg}, #{value & 0xFFFF:#x}']
    for shift in (16, 32, 48):
        if value >> shift & 0xFFFF: out.append(f'movk {reg}, #{value >> shift & 0xFFFF:#x}, lsl #{shift}')
    return '\n  '.join(out)


def trampoline(tables, entry):
    """x16 = call number. Everything but x16 reaches the called function unchanged; x30 still returns to the caller.
    "ret x16" instead of "br x16": a RET needs no BTI landing pad at the target."""
    return f'''.text
.global _start
_start:
  sub sp, sp, #0x130
  stp x0, x1, [sp, #0x00]
  stp x2, x3, [sp, #0x10]
  stp x4, x5, [sp, #0x20]
  stp x6, x7, [sp, #0x30]
  stp x8, x9, [sp, #0x40]
  stp x10, x11, [sp, #0x50]
  stp x12, x13, [sp, #0x60]
  stp x14, x15, [sp, #0x70]
  stp x16, x17, [sp, #0x80]
  stp x18, x19, [sp, #0x90]
  stp x29, x30, [sp, #0xa0]
  stp x20, x21, [sp, #0xb0]
  stp x22, x23, [sp, #0xc0]
  mrs x19, daif
  msr daifset, #15
  mrs x20, ttbr0_el1
  mrs x21, tcr_el1
  {mov64('x0', tables)}
  movz x2, #{TCR_LOW:#x}
  and x1, x21, #0xffffffffffff0000
  orr x1, x1, x2
  dsb ish
  msr ttbr0_el1, x0
  msr tcr_el1, x1
  isb
  tlbi vmalle1
  ic iallu
  dsb nsh
  isb
  mov x0, sp
  {mov64('x16', entry)}
  blr x16
  mov x23, x0
  dsb ish
  msr tcr_el1, x21
  msr ttbr0_el1, x20
  isb
  tlbi vmalle1
  dsb nsh
  isb
  str x23, [sp, #0x80]
  msr daif, x19
  ldp x22, x23, [sp, #0xc0]
  ldp x20, x21, [sp, #0xb0]
  ldp x29, x30, [sp, #0xa0]
  ldp x18, x19, [sp, #0x90]
  ldp x16, x17, [sp, #0x80]
  ldp x14, x15, [sp, #0x70]
  ldp x12, x13, [sp, #0x60]
  ldp x10, x11, [sp, #0x50]
  ldp x8, x9, [sp, #0x40]
  ldp x6, x7, [sp, #0x30]
  ldp x4, x5, [sp, #0x20]
  ldp x2, x3, [sp, #0x10]
  ldp x0, x1, [sp, #0x00]
  add sp, sp, #0x130
  ret x16
'''


def assemble(source, tmp):
    asm, obj, out = (Path(tmp) / n for n in ('t.S', 't.o', 't.bin'))
    asm.write_text(source)
    run('clang', '--target=aarch64-none-elf', '-c', asm, '-o', obj)
    run('llvm-objcopy', '-O', 'binary', '-j', '.text', obj, out)
    return out.read_bytes()


def compile_blob(blob_pa, tmp):
    obj, elf, out, script = (Path(tmp) / n for n in ('b.o', 'b.elf', 'b.bin', 'b.ld'))
    run('clang', '--target=aarch64-none-elf', '-std=gnu11', '-O2', '-Wall', '-Werror', '-Wno-unused-parameter', '-ffreestanding', '-fno-builtin',
        '-fno-stack-protector', '-mgeneral-regs-only', '-fno-pic', '-mcmodel=small', '-mno-outline-atomics', '-mstrict-align',
        f'-DTABLE_PA={blob_pa + TABLE_AT:#x}UL', f'-DSTATE_PA={blob_pa + MB2:#x}UL', f'-I{HERE / "xnu-trace"}', '-c', HERE / 'xnu-trace/trace.c', '-o', obj)
    script.write_text('SECTIONS { . = %#x; .text : { *(.text.first) *(.text*) *(.rodata*) } .bad : { *(.data*) *(.bss*) *(COMMON) } '
                      'ASSERT(SIZEOF(.bad) == 0, "no writable data allowed") /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) } }\n' % blob_pa)
    run('ld.lld', '-T', script, '-e', 'trace_main', obj, '-o', elf)
    assert int(next(l for l in run('llvm-nm', elf).splitlines() if l.endswith(' trace_main')).split()[0], 16) == blob_pa, 'entry moved'
    run('llvm-objcopy', '-O', 'binary', '-j', '.text', elf, out)
    code = out.read_bytes()
    assert len(code) <= TABLE_AT
    return code


def page_tables(blob_pa):
    """L1 plus two L2 tables: the blob's two 2 MiB blocks and the frame buffer, all 1:1."""
    l1, l2_blob, l2_fb = ([0] * 512 for _ in range(3))
    at = blob_pa + PAGES_AT
    block = 0x1 | 1 << 10 | 3 << 8                       # valid block, accessed, inner shareable, memory type 0
    never = 1 << 54 | 1 << 53
    l1[blob_pa >> 30], l1[0xD5100000 >> 30] = at + 0x1000 | 3, at + 0x2000 | 3
    l2_blob[blob_pa >> 21 & 511] = blob_pa | block | 1 << 7 | 1 << 54        # read-only, executable at EL1
    l2_blob[(blob_pa >> 21 & 511) + 1] = blob_pa + MB2 | block | never       # read-write
    for pa in range(0xD5000000, 0xD7C00000, MB2): l2_fb[pa >> 21 & 511] = pa | block | never
    return b''.join(struct.pack('<512Q', *t) for t in (l1, l2_blob, l2_fb))


def make(args):
    data = load_kernel(args.image)
    size = args.image.stat().st_size
    blob_at = (size + MB2 - 1) // MB2 * MB2
    assert blob_at + BLOB_SIZE <= IMAGE_MAX
    blob_pa = IMAGE_PA + blob_at
    assert blob_pa >> 30 == (blob_pa + BLOB_SIZE - 1) >> 30
    with open(args.image, 'rb') as fh, mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) as image, tempfile.TemporaryDirectory(dir=args.out.resolve().parent) as tmp:
        base = image.find(data[:65536])
        assert base > 0 and base % 512 == 0 and image[base:base + len(data)] == data, 'the kernel is not stored in one piece'
        k = Kernel(data, tmp)
        print(len(k.vas), 'symbols, entry', k.name(k.entry))
        cave, cave_end = k.entry + 0x78, k.entry + 0xB68         # the padding UniXNU's entry probe uses: 0x..500 to 0x..ff0
        used = k.offset(cave)
        assert k.word(k.entry) >> 26 == 5 and not any(k.data[used:used + cave_end - cave]), 'the padding after the entry is not empty (use an image without marks)'

        calls, wanted = [], {}
        for f in FUNCTIONS:
            if f not in k.by_name: print('not in this kernel:', f); continue
            start = k.by_name[f]
            for va in range(start, k.end(start), 4):
                w = k.word(va)
                if w >> 26 != 0b100101: continue
                target = va + ((w & 0x3FFFFFF) ^ 0x2000000) * 4 - 0x2000000 * 4
                name = k.by_va.get(target)
                if not name or 'OUTLINED' in name or 'chkstk' in name: continue
                calls.append((va, target, name.lstrip('_'), f.lstrip('_')))
        code = assemble(trampoline(blob_pa + PAGES_AT, blob_pa), tmp)
        room = (cave_end - cave - len(code)) // 8 - 2
        if len(calls) > room:
            print(f'{len(calls)} calls found, tracing the first {room}'); calls = calls[:room]
        assert len(calls) > 20, 'too few calls found: symbols missing?'

        k.write(cave, code)
        at = cave + len(code)
        def stub(number):
            nonlocal at
            k.write(at, struct.pack('<I', 0x52800010 | number << 5) + branch(at + 4, cave))        # movz w16, #number
            at += 8
            return at - 8
        table, strings, offsets = b'', b'', {}
        head = 8 + 16 * len(calls)
        def string(s):
            nonlocal strings
            if s not in offsets: offsets[s] = head + len(strings); strings += s.encode() + b'\0'
            return offsets[s]
        for number, (va, target, name, caller) in enumerate(calls):
            table += struct.pack('<QII', target, string(name), string(caller))
            k.write(va, branch(va, stub(number), link=True))
        table = struct.pack('<II', 0x54524143, len(calls)) + table + strings
        for symbol, number in (('_panic', PANIC), ('_panic_trap_to_debugger', PANIC_VA_LIST)):
            assert symbol in k.by_name, f'{symbol} missing'
            k.write(k.by_name[symbol], branch(k.by_name[symbol], stub(number)))
        assert at <= cave_end
        text = compile_blob(blob_pa, tmp)
        blob = bytearray(BLOB_SIZE)
        blob[:len(text)] = text
        assert TABLE_AT + len(table) <= PAGES_AT
        blob[TABLE_AT:TABLE_AT + len(table)] = table
        blob[PAGES_AT:PAGES_AT + 0x3000] = page_tables(blob_pa)
        new = bytes(k.data)
    chunks = [{'at': base + i, 'old': data[i:i + 512].hex(), 'new': new[i:i + 512].hex()} for i in range(0, len(data), 512) if data[i:i + 512] != new[i:i + 512]]
    changed = sum(a != b for a, b in zip(data, new)) if len(chunks) < 2000 else -1
    assert len(new) == len(data) and 0 < changed < 8192, f'unexpected change size {changed}'
    args.out.write_bytes(gzip.compress(json.dumps({'image_bytes': size, 'blob_at': blob_at, 'blob': blob.hex(), 'chunks': chunks}).encode()))
    print(f'{len(calls)} calls traced, {changed} kernel bytes changed, drawing code at {blob_pa:#x}')
    print(f'wrote {args.out} ({args.out.stat().st_size} bytes)')


def apply(args):
    p = json.loads(gzip.decompress(args.file.read_bytes()))
    size = args.image.stat().st_size
    if size not in (p['image_bytes'], p['blob_at'] + BLOB_SIZE): sys.exit('this trace is for another image')
    old, new = ('new', 'old') if args.undo else ('old', 'new')
    with open(args.image, 'r+b') as image:
        state = set()
        for c in p['chunks']:
            image.seek(c['at']); data = image.read(512).hex()
            state.add('old' if data == c[old] else 'new' if data == c[new] else 'other')
        if state == {'new'}: print('already done'); return
        if state != {'old'}: sys.exit('the image does not hold the expected kernel (remove other marks first); nothing written')
        if not args.undo:
            image.seek(p['blob_at']); image.write(bytes.fromhex(p['blob']))
        for c in p['chunks']:
            image.seek(c['at']); image.write(bytes.fromhex(c[new]))
        if args.undo: image.truncate(p['image_bytes'])
        image.flush(); os.fsync(image.fileno())
    print('trace removed' if args.undo else 'trace added')


def sym(args):
    with tempfile.TemporaryDirectory() as tmp:
        k = Kernel(load_kernel(args.image), tmp)
        for a in args.address: print(a, k.name(int(a, 16)))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='mode', required=True)
    m = sub.add_parser('make'); m.add_argument('image', type=Path); m.add_argument('out', type=Path)
    a = sub.add_parser('apply'); a.add_argument('image', type=Path); a.add_argument('file', type=Path); a.add_argument('--undo', action='store_true')
    s = sub.add_parser('sym'); s.add_argument('image', type=Path); s.add_argument('address', nargs='+')
    args = p.parse_args()
    {'make': make, 'apply': apply, 'sym': sym}[args.mode](args)


if __name__ == '__main__':
    main()
