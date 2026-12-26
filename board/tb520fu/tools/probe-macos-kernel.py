#!/usr/bin/env python3
"""On-screen start marks for the macOS kernel inside a disk image made by make-macos-disk.sh.

make  (VPS)     runs UniXNU's own scripts/patch-xnu-entry-probe.py (--no-reset --panic-screen) on a copy of the kernel and stores
                only the changed bytes in a small file. The kernel is not rebuilt and the image is not changed.
apply (tablet)  writes those bytes into the image after checking that the old bytes match. --undo puts the old bytes back.

Bars below the loader's green one: blue = first XNU instruction reached, magenta = just before the MMU is switched on.
Later panics draw their text on the screen.

usage: probe-macos-kernel.py make  IMAGE OUT --framework ~/tb/UniXNU --uefi ~/tb/mu
       sudo probe-macos-kernel.py apply IMAGE FILE [--undo]
"""
import argparse
import json
import mmap
import os
import subprocess
import sys
import tempfile
from pathlib import Path

NAME = '::/EFI/UniXNU/Payloads/kernel.macho'


def make(args):
    env = dict(os.environ, MTOOLS_SKIP_CHECK='1', UNIXNU_UEFI=str(args.uefi))
    script = args.framework / 'scripts/patch-xnu-entry-probe.py'
    if not script.is_file():
        sys.exit(f'missing {script}')
    kernel = subprocess.run(['mtype', '-i', f'{args.image}@@1M', NAME], stdout=subprocess.PIPE, env=env, check=True).stdout
    with open(args.image, 'rb') as fh, mmap.mmap(fh.fileno(), 0, access=mmap.ACCESS_READ) as image:
        base = image.find(kernel[:65536])
        if base < 0 or base % 512 or image[base:base + len(kernel)] != kernel:
            sys.exit('the kernel is not stored in one piece in this image')
    with tempfile.TemporaryDirectory(dir=args.out.resolve().parent) as tmp:
        copy = Path(tmp) / 'kernel.macho'
        for options in (['--no-reset', '--panic-screen'], ['--no-reset']):
            copy.write_bytes(kernel)
            run = subprocess.run([sys.executable, str(script), str(copy), *options], env=env, text=True,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            print(' '.join(options), '->', 'ok' if run.returncode == 0 else 'refused')
            print(run.stdout[-1500:].strip())
            if run.returncode == 0:
                break
        else:
            sys.exit('no probe fits this kernel')
        new = copy.read_bytes()
    if len(new) != len(kernel):
        sys.exit('the tool changed the kernel size')
    chunks = []
    for at in range(0, len(kernel), 4096):
        old_page, new_page = kernel[at:at + 4096], new[at:at + 4096]
        if old_page != new_page:
            chunks.append({'at': base + at, 'old': old_page.hex(), 'new': new_page.hex()})
    changed = sum(a != b for c in chunks for a, b in zip(bytes.fromhex(c['old']), bytes.fromhex(c['new'])))
    if not 0 < changed <= 16384:
        sys.exit(f'unexpected number of changed bytes: {changed}')
    args.out.write_text(json.dumps({'image_bytes': args.image.stat().st_size, 'options': options, 'chunks': chunks}))
    print(f'{changed} bytes changed in {len(chunks)} pages; wrote {args.out} ({args.out.stat().st_size} bytes)')


def apply(args):
    patch = json.loads(args.file.read_text())
    if args.image.stat().st_size != patch['image_bytes']:
        sys.exit('this patch is for another image')
    old, new = ('new', 'old') if args.undo else ('old', 'new')
    with open(args.image, 'r+b') as image:
        state = []
        for c in patch['chunks']:
            image.seek(c['at'])
            data = image.read(len(c['old']) // 2).hex()
            state.append('old' if data == c[old] else 'new' if data == c[new] else 'other')
        if set(state) == {'new'}:
            print('already done'); return
        if set(state) != {'old'}:
            sys.exit('the image does not hold the expected kernel; nothing written')
        for c in patch['chunks']:
            image.seek(c['at'])
            image.write(bytes.fromhex(c[new]))
        image.flush()
        os.fsync(image.fileno())
    print('marks removed' if args.undo else 'marks added: ' + ' '.join(patch['options']))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='mode', required=True)
    m = sub.add_parser('make')
    m.add_argument('image', type=Path); m.add_argument('out', type=Path)
    m.add_argument('--framework', type=Path, default=Path.home() / 'tb/UniXNU')
    m.add_argument('--uefi', type=Path, required=True)
    a = sub.add_parser('apply')
    a.add_argument('image', type=Path); a.add_argument('file', type=Path); a.add_argument('--undo', action='store_true')
    args = p.parse_args()
    make(args) if args.mode == 'make' else apply(args)


main()
