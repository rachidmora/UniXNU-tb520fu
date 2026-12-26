#!/usr/bin/env python3
"""Adds XNU's "cluster-type" to the CPU nodes of a kernel.macho.adt: E for the two Cortex-A520 (MPIDR 0x000, 0x100), P for the
five Cortex-A720 and the Cortex-X4 (0x200..0x700). The kernel is built for two core types (__ARM_AMP__, MAX_CPU_CLUSTERS 2) and
panics with "Unexpected cluster type 0" without it.

usage: adt-cpu-clusters.py IN.adt OUT.adt            edit a file
       sudo adt-cpu-clusters.py --image IMAGE        edit the ADT inside an image made by make-macos-disk.sh (needs mtools)
"""
import os
import struct
import subprocess
import sys

E_CORES = (0x000, 0x100)
ALL_CORES = tuple(range(0, 0x800, 0x100))
IN_IMAGE = '::/EFI/UniXNU/Payloads/kernel.macho.adt'


def parse(b, at=0):
    np, nc = struct.unpack_from('<II', b, at); at += 8
    assert np < 1000 and nc < 1000, 'not an ADT'
    props, children = [], []
    for _ in range(np):
        name, size = struct.unpack_from('<32sI', b, at); at += 36
        n = size & 0x7FFFFFFF
        assert at + n <= len(b), 'not an ADT'
        props.append([name, size, b[at:at + n]]); at += (n + 3) & ~3
    for _ in range(nc):
        c, at = parse(b, at); children.append(c)
    return (props, children), at


def pack(node):
    props, children = node
    out = struct.pack('<II', len(props), len(children))
    for name, size, v in props: out += name + struct.pack('<I', size) + v + bytes(-len(v) % 4)
    return out + b''.join(pack(c) for c in children)


def get(node, key): return next((v for n, _, v in node[0] if n.split(b'\0')[0] == key), None)


def add_clusters(data):
    tree, end = parse(data)
    assert not any(data[end:]) and pack(tree) == data[:end], 'this ADT does not survive a round trip'
    cpus = next(c for c in tree[1] if get(c, b'name').rstrip(b'\0') == b'cpus')
    seen = []
    for cpu in cpus[1]:
        reg = struct.unpack('<I', get(cpu, b'reg')[:4])[0]
        kind = 'E' if reg in E_CORES else 'P'
        cpu[0][:] = [p for p in cpu[0] if p[0].split(b'\0')[0] != b'cluster-type']
        cpu[0].append([b'cluster-type'.ljust(32, b'\0'), 4, struct.pack('<I', ord(kind))])
        seen.append((reg, kind))
    assert tuple(sorted(r for r, _ in seen)) == ALL_CORES, f'unexpected CPUs: {seen}'
    print(' '.join(f'cpu{i}:{r:#x}={k}' for i, (r, k) in enumerate(seen)))
    return pack(tree)


def main():
    if len(sys.argv) != 3: sys.exit(__doc__)
    if sys.argv[1] != '--image':
        with open(sys.argv[1], 'rb') as f: data = f.read()
        out = add_clusters(data)
        with open(sys.argv[2], 'wb') as f: f.write(out)
        return
    env, disk = dict(os.environ, MTOOLS_SKIP_CHECK='1'), sys.argv[2] + '@@1M'
    data = subprocess.run(['mtype', '-i', disk, IN_IMAGE], stdout=subprocess.PIPE, env=env, check=True).stdout
    out = add_clusters(data)
    if out == data: print('already done'); return
    subprocess.run(['mcopy', '-o', '-i', disk, '-', IN_IMAGE], input=out, env=env, check=True)
    back = subprocess.run(['mtype', '-i', disk, IN_IMAGE], stdout=subprocess.PIPE, env=env, check=True).stdout
    assert back == out, 'read-back differs'
    print(f'ADT in the image updated, {len(data)} -> {len(out)} bytes')


if __name__ == '__main__':
    main()
