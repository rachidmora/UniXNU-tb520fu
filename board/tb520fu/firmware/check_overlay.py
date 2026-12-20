#!/usr/bin/env python3
"""Diagnostic (read-only): test every __fixups__ entry of an overlay against its base tree.
Usage: check_overlay.py base.dtb overlay.dtbo     (needs fdtget)"""
import subprocess, sys

def get(args):
    r = subprocess.run(["fdtget", *args], capture_output=True, text=True)
    return (r.returncode == 0, r.stdout.strip(), r.stderr.strip())

base, ov = sys.argv[1], sys.argv[2]
ok, out, _ = get(["-p", ov, "/__fixups__"])
syms = out.split()
print(len(syms), "fixup symbols")
bad = 0
for s in syms:
    ok, path, err = get([base, "/__symbols__", s])
    if not ok:
        print(f"NO SYMBOL in base: {s}"); bad += 1; continue
    ok, ph, err = get(["-t", "x", base, path, "phandle"])
    if not ok:
        print(f"NO PHANDLE on base node: {s} -> {path}"); bad += 1
    ok, val, err = get(["-t", "s", ov, "/__fixups__", s])
    for loc in val.split(" "):
        parts = loc.rsplit(":", 2)
        if len(parts) != 3: print(f"BAD FIXUP STRING: {s}: {loc!r}"); bad += 1; continue
        npath, prop, off = parts
        okp, hexv, _ = get(["-t", "bx", ov, npath, prop])
        if not okp:
            print(f"FIXUP TARGET MISSING: {s}: {npath}:{prop}"); bad += 1; continue
        n = len(hexv.split())
        if int(off) + 4 > n:
            print(f"PROPERTY TOO SHORT: {s}: {npath}:{prop} has {n} bytes, offset {off}"); bad += 1
print("problems:", bad)
