#!/usr/bin/env python3
"""Brings a macOS test image (make-macos-disk.sh) up to date in place: hardware description (ADT) and kernel arguments.

  - CPU cluster types (adt-cpu-clusters.py)
  - /arm-io/intc: the GICv3 interrupt controller. Without it ArmCpu cannot start and Apple's AppleARMCPU takes the cores and panics
    with "CPU configuration in device tree is invalid". Values: Linux sm8650.dtsi; on the tablet they are compared with the live tree.
  - /chosen kernel-ctrr-to-be-enabled = 0: normally written by iBoot. Without it ml_unsafe_kernel_text() asserts (xnu
    osfmk/arm64/machine_routines.c, first asked by DTrace). 0 = no Apple CTRR hardware; the sheng and vermeer ports use the same value.
  - Kernel arguments: drivers tuned for the TB710FU that start by default are switched off, and so are two debug panics.
Native UFS storage stays off: this tool refuses to write arguments that contain native-source-storage or native-ufs.

usage: sudo update-macos-image.py IMAGE          (needs mtools; run it on the tablet)
"""
import glob
import importlib.util
import os
import re
import struct
import subprocess
import sys
import tomllib
from pathlib import Path

spec = importlib.util.spec_from_file_location('clusters', Path(__file__).with_name('adt-cpu-clusters.py'))
adt = importlib.util.module_from_spec(spec); spec.loader.exec_module(adt)

ADT, TOML = '::/EFI/UniXNU/Payloads/kernel.macho.adt', '::/EFI/UniXNU/unixnu.toml'
GIC = (0x17100000, 0x10000, 0x17180000, 0x200000)
STRIDE, IO_BASE, IO_SIZE = 0x40000, 0x17000000, 0x1000000
ARGS = ['tb710fu-cpufreq=0', 'tb710fu-otg=0', 'tb710fu-backlight=0', 'tb710fu-iris33=0', 'tb710fu-ucsi=0', 'en0=0',
        'ml-timeout-sched-preemption=0', 'sched_preemption_disable_debug_mode=0']


def check_live_gic():
    for path in glob.glob('/proc/device-tree/soc@*/interrupt-controller@17100000/reg'):
        live = Path(path).read_bytes()
        assert len(live) == 32 and struct.unpack('>4Q', live) == GIC, f'the live GIC addresses differ: {live.hex()}'
        print('GIC addresses match this tablet'); return
    print('no live device tree here: GIC addresses not compared')


def prop(name, value): return [name.encode().ljust(32, b'\0'), len(value), value]


def add_gic(data):
    tree, _ = adt.parse(data)
    bus = next(c for c in tree[1] if adt.get(c, b'name') == b'arm-io\0')
    bus[1][:] = [c for c in bus[1] if adt.get(c, b'name') != b'intc\0']
    assert not bus[1], 'arm-io already has other devices'
    for p in bus[0]:
        if p[0].split(b'\0')[0] == b'ranges': p[1:] = [24, struct.pack('<3Q', 0, IO_BASE, IO_SIZE)]
    bus[1].append(([prop('name', b'intc\0'), prop('compatible', b'arm,gic-v3\0'),
                    prop('reg', struct.pack('<4Q', GIC[0] - IO_BASE, GIC[1], GIC[2] - IO_BASE, GIC[3])),
                    prop('#interrupt-cells', struct.pack('<I', 3)), prop('interrupt-controller', b''),
                    prop('redistributor-stride', struct.pack('<Q', STRIDE))], []))
    return adt.pack(tree)


def add_chosen(data):
    tree, _ = adt.parse(data)
    chosen = next(c for c in tree[1] if adt.get(c, b'name') == b'chosen\0')
    key = b'kernel-ctrr-to-be-enabled'
    chosen[0][:] = [p for p in chosen[0] if p[0].split(b'\0')[0] != key]
    chosen[0].append(prop(key.decode(), struct.pack('<I', 0)))
    return adt.pack(tree)


def new_args(text):
    m = re.search(r'(?m)^args = "(.*)"$', text)
    assert m, 'no kernel arguments in unixnu.toml'
    words = m[1].split()
    have = {w.split('=')[0] for w in words}
    words += [a for a in ARGS if a.split('=')[0] not in have]
    line = ' '.join(words)
    assert 'native-source-storage' not in line and 'native-ufs' not in line, 'refusing: storage arguments present'
    assert len(line) < 1000, 'too many kernel arguments'
    text = text[:m.start(1)] + line + text[m.end(1):]
    tomllib.loads(text)
    return text, line


def mtools(image):
    env, disk = dict(os.environ, MTOOLS_SKIP_CHECK='1'), image + '@@1M'
    def read(name): return subprocess.run(['mtype', '-i', disk, name], stdout=subprocess.PIPE, env=env, check=True).stdout
    def write(name, data):
        subprocess.run(['mcopy', '-o', '-i', disk, '-', name], input=data, env=env, check=True)
        assert read(name) == data, f'read-back of {name} differs'
    return read, write


def put_file_map(data, file_map):
    tree, _ = adt.parse(data)
    chosen = next(c for c in tree[1] if adt.get(c, b'name') == b'chosen\0')
    chosen[0][:] = [p for p in chosen[0] if p[0].split(b'\0')[0] != b'tb520fu-file-map']
    chosen[0].append(prop('tb520fu-file-map', file_map))
    return adt.pack(tree)


STORAGE = ('native-source-storage', 'native-ufs-root', 'tb520fu-file-test')


def storage_args(text, extra):
    m = re.search(r'(?m)^args = "(.*)"$', text)
    line = ' '.join([w for w in m[1].split() if w.split('=')[0] not in STORAGE] + extra)
    assert 'data-persist' not in line and len(line) < 1000
    text = text[:m.start(1)] + line + text[m.end(1):]
    tomllib.loads(text)
    return text, line


def set_file_map(image, file_map, extra):
    """Storage arguments go only into an image whose kernel has the read-only storage driver."""
    read, write = mtools(image)
    kernel = read('::/EFI/UniXNU/Payloads/kernel.macho')
    if b'TB520FU file: map ' not in kernel or b'tb520fu-file-map' not in kernel:
        sys.exit('STOP: the kernel in this image does not have the read-only storage driver. Image not changed.')
    new = put_file_map(read(ADT), file_map)
    text, line = storage_args(read(TOML).decode(), extra)
    write(ADT, new); write(TOML, text.encode())
    print(f'file map ({len(file_map)} bytes) and storage arguments written to {image}')
    print('kernel arguments:', line)


def main():
    if len(sys.argv) != 2: sys.exit(__doc__)
    read, write = mtools(sys.argv[1])
    check_live_gic()
    old = read(ADT)
    new = add_chosen(add_gic(adt.add_clusters(old)))
    text, line = new_args(read(TOML).decode())
    write(ADT, new); write(TOML, text.encode())
    print(f'hardware description: {len(old)} -> {len(new)} bytes, interrupt controller and kernel-ctrr-to-be-enabled present')
    print('kernel arguments:', line)


if __name__ == '__main__':
    main()
