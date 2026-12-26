#!/usr/bin/env python3
"""Makes room for Windows on the TB520FU: Android's userdata gets smaller, the free space becomes two new partitions.
Run on the tablet, in Linux.

  sudo python3 make-room.py                         shows the plan, changes nothing
  sudo python3 make-room.py --apply BACKUP.tar.gz   checks the backup, asks, then writes the new partition table

Only the table of /dev/sda is written: the end of partition 16 (userdata), and the new entries 18 (win_esp) and 19 (windows).
Every other entry, linux included, stays byte for byte the same, and no partition content is touched. Android's data is lost: its
file system no longer fits and has to be formatted from recovery. Undo: windows/check-storage.py and backup-small.py saved the old table.
"""
import hashlib, json, os, struct, subprocess, sys, tarfile, uuid, zlib
from pathlib import Path

SEC, MIB = 4096, 256                              # blocks per MiB
DISK = '/dev/sda'
USERDATA = (16, 'userdata', 5972392, 33621759)    # MEASURED-STOCK.md, checked against the disk
LINUX = (17, 'linux', 33621760, 60884986)
KEEP_GIB, ESP_MIB = 25, 512
ESP_TYPE = uuid.UUID('C12A7328-F81F-11D2-BA4B-00A0C93EC93B').bytes_le
BASIC = uuid.UUID('EBD0A0A2-B9E5-4433-87C0-68B6B72699C7').bytes_le


def stop(text): sys.exit('STOP, nothing changed: ' + text)


def header(fd, lba):
    h = os.pread(fd, SEC, lba * SEC)
    size, crc = struct.unpack_from('<II', h, 12)
    if h[:8] != b'EFI PART' or not 92 <= size <= SEC or zlib.crc32(h[:16] + bytes(4) + h[20:size]) != crc: stop(f'bad table header at block {lba}')
    f = dict(zip(('my', 'alt', 'first', 'last'), struct.unpack_from('<4Q', h, 24)))
    f['ent'], f['n'], f['esz'], ecrc = struct.unpack_from('<QIII', h, 72)
    if f['esz'] != 128 or f['n'] > 1024: stop('unexpected table layout')
    arr = os.pread(fd, f['n'] * 128, f['ent'] * SEC)
    if zlib.crc32(arr) != ecrc or f['my'] != lba: stop('bad partition table')
    return bytearray(h), bytearray(arr), f


def entry(arr, i):
    e = arr[(i - 1) * 128:i * 128]
    if len(e) < 128 or e[:16] == bytes(16): return None
    a, z = struct.unpack_from('<QQ', e, 32)
    return (i, e[56:128].decode('utf-16-le').split('\0')[0], a, z)


def make(kind, name, first, last): return kind + uuid.uuid4().bytes_le + struct.pack('<QQQ', first, last, 0) + name.encode('utf-16-le').ljust(72, b'\0')


def plan(arr, f):
    if entry(arr, 16) != USERDATA or entry(arr, 17) != LINUX: stop(f'partitions 16/17 are not as measured: {entry(arr, 16)} {entry(arr, 17)}')
    if f['n'] < 19: stop('the table has no room for two more entries')
    for i in range(18, f['n'] + 1):
        if entry(arr, i): stop(f'entry {i} is already used: {entry(arr, i)}')
    esp = -(-(USERDATA[2] + KEEP_GIB * 1024 * MIB) // MIB) * MIB
    win = esp + ESP_MIB * MIB
    new = bytearray(arr)
    struct.pack_into('<Q', new, 15 * 128 + 40, esp - 1)
    new[17 * 128:18 * 128] = make(ESP_TYPE, 'win_esp', esp, win - 1)
    new[18 * 128:19 * 128] = make(BASIC, 'windows', win, USERDATA[3])
    used = sorted((e[2], e[3], e[1]) for i in range(1, f['n'] + 1) if (e := entry(new, i)))
    if used[0][0] < f['first'] or used[-1][1] > f['last'] or any(a[1] >= b[0] for a, b in zip(used, used[1:])): stop('the new table would overlap')
    ids = [bytes(new[i * 128 + 16:i * 128 + 32]) for i in range(f['n']) if new[i * 128:i * 128 + 16] != bytes(16)]
    if len(set(ids)) != len(ids): stop('duplicate IDs')
    changed = [i + 1 for i in range(f['n']) if new[i * 128:i * 128 + 128] != arr[i * 128:i * 128 + 128]]
    assert changed == [16, 18, 19] and new[15 * 128:15 * 128 + 40] == arr[15 * 128:15 * 128 + 40] and new[15 * 128 + 48:16 * 128] == arr[15 * 128 + 48:16 * 128]
    return new


def show(title, arr, indexes):
    print(title)
    for i in indexes:
        e = entry(arr, i)
        if e: print(f'  {i:3} {e[1]:10} blocks {e[2]:>9} - {e[3]:>9}  {(e[3] - e[2] + 1) * SEC / 2**30:7.1f} GiB')


def write_table(fd, h, new, f):
    struct.pack_into('<I', h, 88, zlib.crc32(new))
    size, = struct.unpack_from('<I', h, 12)
    h[16:20] = bytes(4); struct.pack_into('<I', h, 16, zlib.crc32(h[:size]))
    for data, lba in ((new, f['ent']), (h, f['my'])):
        if os.pwrite(fd, data, lba * SEC) != len(data): raise OSError('short write')
        os.fsync(fd)


def check_backup(path, fd, arr, f):
    with tarfile.open(path, 'r:gz') as tar:
        record = json.load(tar.extractfile('sha256.json')); data = tar.extractfile('sda/table-start.bin').read()
    if hashlib.sha256(data).hexdigest() != record['sda/table-start.bin'] or len(record) < 100: stop('this backup is not complete')
    if data != os.pread(fd, len(data), 0): stop('the table in the backup is not the table on the disk')


def main():
    args = sys.argv[1:]
    apply = len(args) == 2 and args[0] == '--apply'
    if args and not apply: sys.exit(__doc__)
    disk = os.environ.get('TEST_DISK', DISK)
    fd = os.open(disk, os.O_RDONLY)
    h1, arr, f1 = header(fd, 1); h2, arr2, f2 = header(fd, f1['alt'])
    if arr != arr2 or f2['alt'] != 1: stop('main and backup table differ')
    new = plan(arr, f1)
    show('NOW', arr, (16, 17)); show('AFTER', new, (16, 18, 19, 17))
    if not apply: print('Plan only. Nothing was changed.'); return
    check_backup(args[1], fd, arr, f1); print('backup matches this tablet')
    if disk == DISK:
        mounts = subprocess.run(['findmnt', '-rno', 'SOURCE'], capture_output=True, text=True).stdout
        if any(l.split('[')[0] == '/dev/sda16' for l in mounts.split()): stop('userdata is mounted')
        if any(os.scandir('/sys/class/block/sda16/holders')): stop('userdata is in use')
    if input('All Android data will be lost. Linux stays. Type SHRINK ANDROID to continue: ') != 'SHRINK ANDROID': stop('not confirmed')
    os.close(fd); fd = os.open(disk, os.O_RDWR)
    write_table(fd, h2, new, f2)                  # backup table first: at every moment one of the two tables is valid
    write_table(fd, h1, new, f1)
    os.close(fd); os.sync()
    if disk == DISK: subprocess.run(['blockdev', '--flushbufs', disk])
    fd = os.open(disk, os.O_RDONLY)
    _, a, g = header(fd, 1); _, b, _ = header(fd, g['alt'])
    if a != new or b != new: sys.exit('WRITTEN, BUT THE READ-BACK DIFFERS. Do not restart. Send this message.')
    print('OK: both tables written and read back. Restart Linux now, so that it sees the new partitions.')


if __name__ == '__main__': main()
