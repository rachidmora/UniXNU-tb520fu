#!/usr/bin/env python3
"""Diagnostic (read-only on inputs): apply a DTBO one fragment at a time and report which fragments fail.
Usage: bisect_overlay.py base.dtb overlay.dtbo   (needs fdtget, fdtput, fdtoverlay)"""
import re, shutil, subprocess, sys, tempfile
from pathlib import Path

def run(*a):
    r = subprocess.run(a, capture_output=True, text=True); return r.returncode, r.stdout.strip(), r.stderr.strip()

base, ov = Path(sys.argv[1]), Path(sys.argv[2])
_, kids, _ = run("fdtget", "-l", str(ov), "/")
frags = [k for k in kids.split() if k.startswith("fragment@")]
print(len(frags), "fragments")
failed = []
for f in frags:
    with tempfile.TemporaryDirectory() as d:
        t = Path(d) / "o.dtbo"; shutil.copy(ov, t)
        for g in frags:
            if g != f: run("fdtput", "-r", str(t), "/" + g)
        _, props, _ = run("fdtget", "-p", str(t), "/__fixups__")
        for p in props.split():
            _, val, _ = run("fdtget", "-t", "s", str(t), "/__fixups__", p)
            keep = [x for x in val.split(" ") if x.startswith(f"/{f}/") or x.startswith(f"/{f}:")]
            if keep: run("fdtput", "-t", "s", str(t), "/__fixups__", p, *keep)
            else: run("fdtput", "-d", str(t), "/__fixups__", p)
        _, props, _ = run("fdtget", "-p", str(t), "/__symbols__")
        for p in props.split():
            _, val, _ = run("fdtget", "-t", "s", str(t), "/__symbols__", p)
            if not val.startswith(f"/{f}/"): run("fdtput", "-d", str(t), "/__symbols__", p)
        _, lk, _ = run("fdtget", "-l", str(t), "/__local_fixups__")
        for g in lk.split():
            if g != f: run("fdtput", "-r", str(t), "/__local_fixups__/" + g)
        rc, _, err = run("fdtoverlay", "-i", str(base), "-o", str(Path(d) / "c.dtb"), str(t))
        if rc: failed.append(f); print("FAIL", f, err.splitlines()[0] if err else "")
print("failed fragments:", len(failed), failed[:20])
