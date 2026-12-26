#!/usr/bin/env python3
"""TB520FU: run UniXNU's own ADT generator on the fixed live FDT, without the full build.

usage: make-adt.py --unixnu DIR --board BOARD.toml --dtb FIXED.dtb --out kernel.macho.adt [--unique-chip-id HEX]

--unixnu : a UniXNU checkout (profiles/ and scripts/unixnu/ are used)
--board  : the board file (default: board/tb520fu/board.toml.draft in this repo)
Merges profiles exactly like scripts/unixnu/profiles.load(): arch + soc + os profile + board, then the board's
[os_overrides."<os profile>"] table; calls scripts/unixnu/devicetree.generate().
"""
import argparse, sys, tomllib
from copy import deepcopy
from pathlib import Path

def merge(base, overlay):
    result = deepcopy(base)
    for k, v in overlay.items():
        result[k] = merge(result[k], v) if isinstance(v, dict) and isinstance(result.get(k), dict) else deepcopy(v)
    return result

def load(p):
    return tomllib.loads(Path(p).read_text())

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--unixnu', required=True)
    ap.add_argument('--board', default=str(Path(__file__).resolve().parents[1] / 'board.toml.draft'))
    ap.add_argument('--soc', default=str(Path(__file__).resolve().parents[3] / 'soc/soc.toml'))
    ap.add_argument('--dtb', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--unique-chip-id', default='0x1')
    a = ap.parse_args()
    root = Path(a.unixnu)
    sys.path.insert(0, str(root / 'scripts'))
    from unixnu.devicetree import generate
    board = load(a.board)
    os_name = board['board']['os_profile']
    os_root = root / 'profiles/os' / os_name
    arch = load(os_root / 'profile.toml').get('os', {}).get('arch', 'arm64')
    merged = {}
    for p in (root / 'profiles/arch' / arch / 'profile.toml', a.soc, os_root / 'profile.toml', a.board):
        merged = merge(merged, load(p))
    over = merged.pop('os_overrides', {})
    chosen = deepcopy(over.get(os_name, {}))
    removed = chosen.pop('remove', [])
    merged = merge(merged, chosen)
    for dotted in removed:
        *parents, leaf = dotted.split('.')
        node = merged
        for k in parents:
            node = node.get(k, {})
        node.pop(leaf, None)
    blob = generate(a.dtb, merged, unique_chip_id=a.unique_chip_id)
    # The live FDT has no unixnu,cluster-type; this kernel needs it.
    import importlib.util
    spec = importlib.util.spec_from_file_location('clusters', Path(__file__).with_name('adt-cpu-clusters.py'))
    clusters = importlib.util.module_from_spec(spec); spec.loader.exec_module(clusters)
    blob = clusters.add_clusters(blob)
    Path(a.out).write_bytes(blob)
    print(f'wrote {a.out}: {len(blob)} bytes')
    import hashlib; print('sha256', hashlib.sha256(blob).hexdigest())

if __name__ == '__main__':
    main()
