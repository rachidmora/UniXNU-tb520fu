#!/bin/bash
# Read-only: does the installer's Windows have what VHF (the virtual keyboard layer) needs? Compares it with full Windows.
# Usage: check-vhf.sh <Microsoft ESD>        Needs wimtools and python3-hivex.
set -euo pipefail
ESD=${1:?usage: check-vhf.sh file.esd}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/pe" "$T/full"
wimlib-imagex extract "$ESD" 3 /Windows/INF/hidvhf.inf /Windows/System32/config/SYSTEM /Windows/System32/config/DRIVERS \
  --dest-dir="$T/pe" --no-acls >/dev/null
wimlib-imagex extract "$ESD" 4 /Windows/INF/hidvhf.inf /Windows/INF/mshidkmdf.inf /Windows/System32/config/SYSTEM \
  /Windows/System32/config/DRIVERS --dest-dir="$T/full" --no-acls >/dev/null
cmp -s "$T/pe/hidvhf.inf" "$T/full/hidvhf.inf" && echo "hidvhf.inf: same in both" || echo "hidvhf.inf: DIFFERENT"
echo "== tools in the installer"
wimlib-imagex dir "$ESD" 3 | grep -iE '^/Windows/System32/(pnputil|reg|devcon|drvload|notepad|osk)\.exe$' || true
python3 -I - "$T" <<'PY'
import sys, hivex
T = sys.argv[1]
for f in ('hidvhf.inf', 'mshidkmdf.inf'):
    b = open(f'{T}/full/{f}', 'rb').read()
    s = b.decode('utf-16') if b[:2] in (b'\xff\xfe', b'\xfe\xff') else b.decode('utf-8-sig', 'replace')
    print('=====', f)
    print('\n'.join(l.rstrip() for l in s.splitlines() if l.strip() and not l.lstrip().startswith(';')))
def walk(h, path):
    n = h.root()
    for p in path.split('\\'):
        n = h.node_get_child(n, p)
        if n is None: return None
    return n
for w in ('pe', 'full'):
    print('=====', w, 'services')
    h = hivex.Hivex(f'{T}/{w}/SYSTEM')
    for s in ('vhf', 'mshidkmdf', 'kbdhid', 'kbdclass', 'HidUsb'):
        n = walk(h, 'ControlSet001\\Services\\' + s)
        if n is None: print(s, 'MISSING'); continue
        d = {}
        for v in h.node_values(n):
            k = h.value_key(v); t = h.value_type(v)[0]
            if k in ('Start', 'ImagePath', 'Type'): d[k] = h.value_dword(v) if t == 4 else h.value_string(v)
        print(s, d)
    h = hivex.Hivex(f'{T}/{w}/DRIVERS')
    print('=====', w, 'driver database')
    n = walk(h, 'DriverDatabase\\DriverPackages')
    if n is None: print('no DriverPackages')
    else:
        names = [h.node_name(c) for c in h.node_children(n)]
        print(len(names), 'packages;', [x for x in names if any(k in x.lower() for k in ('vhf', 'mshidkmdf', 'keyboard.inf', 'input.inf'))])
PY
