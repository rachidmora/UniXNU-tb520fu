#!/usr/bin/env python3
"""Read-only: compare the stock modules the TB520FU package names against a PadFirmware section index.
Usage: check_sections.py <sections-dir>   (the directory that holds index.json)"""
import json, re, sys
from pathlib import Path

sections = Path(sys.argv[1])
doc = json.loads((sections / "index.json").read_text())
pkg = Path(__file__).resolve().parent / "Platforms/Lenovo/tb520fuPkg"
required = set()
files = list((pkg / "Include").glob("*.inc")) + list(pkg.glob("*.fdf")) + list(pkg.glob("*.dsc"))
for p in files:
    for line in p.read_text().splitlines():
        if line.lstrip().startswith("#"):
            continue
        m = re.search(r"Binaries/tb520fu/([^\s]+)", line)
        if m:
            required.add(m[1])
modules = {e["module_path"] for e in doc["modules"] if e["module_path"]}
raw = {e["ui"] for e in doc["modules"] if e["ui"]}
missing = []
for ref in sorted(required):
    if ref.startswith("RawFiles/"):
        ok = Path(ref).name in raw
    else:
        ok = ref in modules
    if not ok:
        missing.append(ref)
print(f"required={len(required)} missing={len(missing)}")
for m in missing:
    print("MISSING:", m)
