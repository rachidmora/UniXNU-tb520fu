#!/usr/bin/env python3
"""Compose the stock DTB the bootloader selects (vendor_boot DTB table + dtbo overlay) for the TB520FU.
Read-only on the inputs. Needs fdtoverlay and fdtput (package device-tree-compiler).
Usage: compose_dtb.py --vendor-boot vendor_boot.img --dtbo dtbo.img --dtb-idx 6 --dtbo-idx 37 --out tb520fu.dtb"""
import argparse, hashlib, struct, subprocess, tempfile
from pathlib import Path

def align(n, a): return (n + a - 1) // a * a

def root_properties(data):
    magic, size, off_struct, off_strings = struct.unpack_from(">4I", data)
    if magic != 0xD00DFEED or size != len(data):
        raise SystemExit("Invalid FDT header/size")
    values, depth, at = {}, -1, off_struct
    while at + 4 <= size:
        token, = struct.unpack_from(">I", data, at); at += 4
        if token == 1:
            depth += 1; at = (data.index(b"\0", at) + 4) & ~3
        elif token == 2: depth -= 1
        elif token == 3:
            length, nameoff = struct.unpack_from(">II", data, at); at += 8
            name = data[off_strings + nameoff:data.index(b"\0", off_strings + nameoff)].decode()
            if depth == 0: values[name] = data[at:at + length]
            at = (at + length + 3) & ~3
        elif token == 4: continue
        elif token == 9: return values
        else: raise SystemExit("Unknown FDT token")
    raise SystemExit("Missing FDT end token")

def vendor_boot_dtbs(img):
    if img[:8] != b"VNDRBOOT": raise SystemExit("not a vendor_boot image")
    version, page = struct.unpack_from("<II", img, 8)
    if version != 4: raise SystemExit(f"unsupported vendor_boot header version {version}")
    ramdisk_size, = struct.unpack_from("<I", img, 24)
    # v4 layout: magic8 ver4 page4 kaddr4 raddr4 ramdisk_size4 cmdline2048 tags4 name16 header_size4 dtb_size4
    off = 8 + 4 + 4 + 4 + 4 + 4 + 2048 + 4 + 16
    header_size, dtb_size = struct.unpack_from("<II", img, off)
    start = align(header_size, page) + align(ramdisk_size, page)
    blob = img[start:start + dtb_size]
    bases, at = [], 0
    while at < len(blob):
        magic, length = struct.unpack_from(">II", blob, at)
        if magic != 0xD00DFEED or length < 40 or at + length > len(blob):
            raise SystemExit("Invalid concatenated stock FDT")
        bases.append(blob[at:at + length]); at += length
    return bases

def main():
    a = argparse.ArgumentParser()
    a.add_argument("--vendor-boot", required=True, type=Path); a.add_argument("--dtbo", required=True, type=Path)
    a.add_argument("--dtb-idx", required=True, type=int); a.add_argument("--dtbo-idx", required=True, type=int)
    a.add_argument("--out", required=True, type=Path)
    a = a.parse_args()
    bases = vendor_boot_dtbs(a.vendor_boot.read_bytes())
    dtbo = a.dtbo.read_bytes()
    magic, total, header, entry_size, count, entries, _page, version = struct.unpack_from(">8I", dtbo)
    if magic != 0xD7B7AB1E or version != 0 or entry_size < 32 or header < 32 or total > len(dtbo):
        raise SystemExit("Unrecognized Android DTBO table")
    if not (a.dtb_idx < len(bases) and a.dtbo_idx < count):
        raise SystemExit(f"selection outside table: {len(bases)} base trees, {count} overlays")
    length, offset = struct.unpack_from(">II", dtbo, entries + a.dtbo_idx * entry_size)
    base, overlay = bases[a.dtb_idx], dtbo[offset:offset + length]
    metadata = root_properties(overlay)
    with tempfile.TemporaryDirectory() as d:
        d = Path(d); (d / "base.dtb").write_bytes(base); (d / "o.dtbo").write_bytes(overlay)
        # This overlay carries two Wi-Fi variants, so some __symbols__ labels hold two paths; libfdt accepts one.
        names = subprocess.run(["fdtget", "-p", d / "o.dtbo", "/__symbols__"], capture_output=True, text=True, check=True).stdout.split()
        fixed = 0
        for name in names:
            val = subprocess.run(["fdtget", "-t", "s", d / "o.dtbo", "/__symbols__", name], capture_output=True, text=True, check=True).stdout.split()
            if len(val) > 1:
                subprocess.run(["fdtput", "-t", "s", d / "o.dtbo", "/__symbols__", name, val[0]], check=True); fixed += 1
        print(f"overlay labels with several paths reduced to the first: {fixed}")
        subprocess.run(["fdtoverlay", "-i", d / "base.dtb", "-o", d / "c.dtb", d / "o.dtbo"], check=True)
        for name, value in metadata.items():   # selector metadata lives on the DTBO root
            subprocess.run(["fdtput", "-t", "bx", d / "c.dtb", "/", name, *[f"{b:02x}" for b in value]], check=True)
        out = (d / "c.dtb").read_bytes()
    actual = root_properties(out)
    if any(actual.get(n) != v for n, v in metadata.items()): raise SystemExit("selector metadata differs from the DTBO")
    a.out.parent.mkdir(parents=True, exist_ok=True); a.out.write_bytes(out)
    h = lambda b: hashlib.sha256(b).hexdigest()
    print(f"{len(bases)} base trees, {count} overlays; base {a.dtb_idx} {h(base)[:12]}, overlay {a.dtbo_idx} {h(overlay)[:12]}")
    for n in ("compatible", "qcom,msm-id", "qcom,board-id", "qcom,pmic-id"):
        print(f"  {n}: {actual.get(n, b'').hex()[:80]}")
    print(f"wrote {a.out}: {len(out)} bytes sha256 {h(out)}")

main()
