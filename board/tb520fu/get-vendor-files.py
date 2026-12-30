#!/usr/bin/env python3
"""Copy vendor files out of Android's super partition, read only. Run on the tablet's Linux with sudo.

Maps vendor_b (or vendor_a) read only with dmsetup, mounts it read only, copies firmware/ and
etc/sensors/ to ~/tb520-inputs/vendor, then unmounts and removes the mapping.
These files are private: never commit them to a public repository.
"""
import os, shutil, struct, subprocess, sys, tempfile
from pathlib import Path

SUPER = '/dev/disk/by-partlabel/super'
NAME = 'tb520vendor'


def partitions(dev):
    with open(dev, 'rb') as f:
        f.seek(4096); geo = f.read(52)
        if struct.unpack_from('<I', geo)[0] != 0x616c4467: sys.exit('STOP: no Android super layout found')
        max_size, slots = struct.unpack_from('<II', geo, 40)
        found = {}
        for slot in range(slots):
            f.seek(4096 * 3 + max_size * slot); head = f.read(128)
            if struct.unpack_from('<I', head)[0] != 0x414c5030: continue
            size = struct.unpack_from('<I', head, 8)[0]
            p_off, p_num, p_size = struct.unpack_from('<III', head, 80)
            e_off, _, e_size = struct.unpack_from('<III', head, 92)
            f.seek(4096 * 3 + max_size * slot + size)
            tables = f.read(struct.unpack_from('<I', head, 44)[0])
            for i in range(p_num):
                at = p_off + i * p_size
                name = tables[at:at + 36].split(b'\0')[0].decode()
                first, count = struct.unpack_from('<II', tables, at + 40)
                lines, start = [], 0
                for k in range(first, first + count):
                    n, kind, data, _ = struct.unpack_from('<QIQI', tables, e_off + k * e_size)
                    if kind != 0: lines = []; break
                    lines.append((start, n, data)); start += n
                if lines: found.setdefault(name, lines)
    return found


def main():
    if os.geteuid(): sys.exit('run with sudo')
    parts = partitions(SUPER)
    name = next((n for n in ('vendor_b', 'vendor_a', 'vendor') if n in parts), None)
    if not name: sys.exit('STOP: no vendor partition. Found: ' + ' '.join(sorted(parts)))
    real = os.path.realpath(SUPER)
    table = ''.join(f'{s} {n} linear {real} {d}\n' for s, n, d in parts[name])
    user = os.environ.get('SUDO_USER', 'root')
    out = Path(os.path.expanduser('~' + user)) / 'tb520-inputs' / 'vendor'
    mnt = tempfile.mkdtemp()
    subprocess.run(['dmsetup', 'create', NAME, '--readonly'], input=table, text=True, check=True)
    mounted = False
    try:
        subprocess.run(['mount', '-o', 'ro', f'/dev/mapper/{NAME}', mnt], check=True)
        mounted = True
        for sub in ('firmware', 'etc/sensors'):
            src = Path(mnt) / sub
            if src.is_dir():
                shutil.copytree(src, out / sub, symlinks=True, dirs_exist_ok=True)
                print('copied', sub)
            else:
                print('not in', name, ':', sub)
    finally:
        if mounted: subprocess.run(['umount', mnt])
        subprocess.run(['dmsetup', 'remove', NAME])
        os.rmdir(mnt)
    if out.exists(): subprocess.run(['chown', '-R', f'{user}:', str(out.parent)])
    found = list(out.rglob('vpu33*'))
    print(name, '->', out)
    print('video firmware:', ', '.join(str(p.relative_to(out)) for p in found) or 'NOT FOUND')


main()
