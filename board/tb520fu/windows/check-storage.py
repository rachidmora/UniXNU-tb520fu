#!/usr/bin/env python3
"""Read-only check of the internal storage before Windows is allowed to see it. Run on the tablet, in Linux, with sudo.

Looks for partition or disk IDs used twice on the UFS units. TB710FU-WOA (tools/gpt_audit.py) reports that on another SM8650 phone
Windows' storage driver rewrote the partition tables of all six units because IDs were duplicated.
Also copies the partition tables (not the partitions) to ./gpt-backup and prints sizes for planning the full backup.
Opens the disks for reading only.
"""
import os, struct, sys, uuid, zlib
from pathlib import Path


def tables(path):
    """(sector size, header, entry array, head bytes, tail bytes) or None"""
    fd = os.open(path, os.O_RDONLY)
    try:
        size = os.lseek(fd, 0, os.SEEK_END)
        for sec in (4096, 512):
            h = os.pread(fd, sec, sec)
            if h[:8] != b"EFI PART": continue
            hsz, crc = struct.unpack_from("<II", h, 12)
            alt, first, last = struct.unpack_from("<QQQ", h, 32)
            ent, n, esz, ecrc = struct.unpack_from("<QIII", h, 72)
            if not (92 <= hsz <= sec and n <= 4096 and 128 <= esz <= 4096): return None
            arr = os.pread(fd, n * esz, ent * sec)
            ok = zlib.crc32(h[:16] + b"\0\0\0\0" + h[20:hsz]) == crc and zlib.crc32(arr) == ecrc
            b = os.pread(fd, sec, alt * sec)
            ok2 = b[:8] == b"EFI PART" and alt * sec + sec == size
            head = os.pread(fd, first * sec, 0)
            tail = os.pread(fd, size - (last + 1) * sec, (last + 1) * sec)
            return dict(sec=sec, size=size, ok=ok, ok2=ok2, disk=uuid.UUID(bytes_le=h[56:72]), arr=arr, n=n, esz=esz, head=head, tail=tail)
        return None
    finally:
        os.close(fd)


def main():
    disks = sys.argv[1:] or sorted(str(p) for p in Path("/dev").glob("sd?"))
    out = Path("gpt-backup"); out.mkdir(exist_ok=True)
    ids, dup, total = {}, 0, 0
    for d in disks:
        t = tables(d)
        if not t: print(f"{d}: no partition table found"); continue
        parts = []
        for i in range(t["n"]):
            e = t["arr"][i * t["esz"]:(i + 1) * t["esz"]]
            if e[:16] == bytes(16): continue
            a, z = struct.unpack_from("<QQ", e, 32)
            name = e[56:128].decode("utf-16-le", "replace").split("\0")[0]
            parts.append((i + 1, name, (z - a + 1) * t["sec"]))
            ids.setdefault(uuid.UUID(bytes_le=e[16:32]), []).append(f"{d}{i + 1}:{name}")
        ids.setdefault(t["disk"], []).append(f"{d}:disk-id")
        base = out / Path(d).name
        base.with_suffix(".head").write_bytes(t["head"]); base.with_suffix(".tail").write_bytes(t["tail"])
        print(f"{d}: {t['size'] / 2**30:.2f} GiB, sector {t['sec']}, {len(parts)} partitions, "
              f"main table {'ok' if t['ok'] else 'BAD'}, backup table {'ok' if t['ok2'] else 'BAD'}")
        for i, name, s in parts:
            if s >= 2**30: print(f"    {i:3} {name:20} {s / 2**30:8.1f} GiB")
        total += sum(s for _, _, s in parts if s < 2**30)
    for k, v in ids.items():
        if len(v) > 1 or k.int == 0:
            dup += 1
            if dup <= 40: print("DUPLICATE" if k.int else "EMPTY ID", k, " ".join(v[:6]))
    print(f"small partitions together: {total / 2**30:.2f} GiB")
    print(f"duplicate or empty IDs: {dup}")
    print("tables saved in", out.resolve())


main()
