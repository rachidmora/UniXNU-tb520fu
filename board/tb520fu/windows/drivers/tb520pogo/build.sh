#!/bin/bash
# Builds tb520pogo.sys (keyboard cover driver for Windows) on the VPS. Source: TB710FU-WOA (MIT) at a fixed commit plus
# tb520pogo.patch. The WDK/SDK files come from Microsoft's NuGet packages; by using them you accept Microsoft's licence.
# They stay in $WORK and are not part of this repository.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}
COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
for t in clang lld-link git curl python3 patch; do command -v "$t" >/dev/null || { echo "missing $t: apt install clang lld llvm git curl python3 patch" >&2; exit 1; }; done
mkdir -p "$WORK/wdk" "$WORK/out"; cd "$WORK"

if [ ! -d src/.git ]; then git clone -q --filter=blob:none --no-checkout https://github.com/deinthoedoka/TB710FU-WOA src; fi
git -C src checkout -qf "$COMMIT" -- drivers/tb710pogo LICENSE
rm -rf build; mkdir build; cp -r src/drivers build/
patch -d build --batch --forward -p1 -i "$HERE/tb520pogo.patch" >/dev/null

latest() { curl -sSfL "https://api.nuget.org/v3-flatcontainer/$1/index.json" | python3 -Ic 'import json,sys
v=[x for x in json.load(sys.stdin)["versions"] if x.startswith("10.0.26100.") and "-" not in x]
print(max(v,key=lambda x:[int(i) for i in x.split(".")]))'; }
if [ ! -f wdk/.ready ]; then
  for p in microsoft.windows.wdk.arm64 microsoft.windows.sdk.cpp; do
    v=$(latest $p); echo "downloading $p $v"
    curl -SfL -o wdk/$p.zip "https://api.nuget.org/v3-flatcontainer/$p/$v/$p.$v.nupkg"
    # only the headers and ARM64 kernel libraries
    python3 -I - wdk/$p.zip wdk/$p <<'PY'
import sys, zipfile
from pathlib import Path
from urllib.parse import unquote
out = Path(sys.argv[2]).resolve(); n = 0
with zipfile.ZipFile(sys.argv[1]) as z:
    for i in z.infolist():
        name = unquote(i.filename); low = name.lower()
        keep = low.startswith('c/include/') or (low.startswith('c/lib/') and '/arm64/' in low and ('/km/' in low or '/kmdf/' in low))
        if i.is_dir() or not keep: continue
        dst = (out / name).resolve(); assert dst.is_relative_to(out), name
        dst.parent.mkdir(parents=True, exist_ok=True); dst.write_bytes(z.read(i)); n += 1
print(n, 'files'); assert n
PY
    rm -f wdk/$p.zip
  done
  touch wdk/.ready
fi

# Windows headers rely on a case-insensitive file system: give clang an overlay instead of renaming files.
python3 -I - "$WORK" > vfs.json <<'PY'
import json, os, sys
roots = []
for pkg in ('microsoft.windows.wdk.arm64', 'microsoft.windows.sdk.cpp'):
    for d, _, files in os.walk(os.path.join(sys.argv[1], 'wdk', pkg)):
        fs = [{'name': f, 'type': 'file', 'external-contents': os.path.join(d, f)} for f in files if f.lower().endswith(('.h', '.inl'))]
        if fs: roots.append({'name': d, 'type': 'directory', 'contents': fs})
json.dump({'version': 0, 'case-sensitive': 'false', 'roots': roots}, sys.stdout)
PY
inc() { find wdk -type d -ipath "*/include/$1" -print; }
INC=(); for d in '10.0.*/km/crt' '10.0.*/km' '10.0.*/shared' '10.0.*/ucrt' 'wdf/kmdf/1.15'; do
  found=$(inc "$d"); [ -n "$found" ] || { echo "WDK folder not found: $d" >&2; exit 1; }
  while read -r x; do INC+=(-isystem "$WORK/$x"); done <<< "$found"
done
lib() { find wdk -type f -iname "$1" -ipath "*arm64*" ${2:+-ipath "*$2*"} -print -quit | grep . || { echo "library not found: $1" >&2; exit 1; }; }

S=build/drivers/tb710pogo; OBJ=()
for f in pogo pogo_hw pogo_proto pogo_log pogo_keys pogo_scan pogo_touch pogo_button pogo_diag; do
  clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -ffreestanding -fno-stack-protector -mno-outline-atomics -mgeneral-regs-only \
    -D_KERNEL_MODE=1 -D_ARM64_=1 -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00 -DNTDDI_VERSION=0x0A000000 \
    -ivfsoverlay "$WORK/vfs.json" "${INC[@]}" -I"$S" -Wall -Wno-unused-parameter -c "$S/$f.c" -o "out/$f.obj"
  OBJ+=("out/$f.obj")
done
LIBS=(); for l in wdfdriverentry.lib wdfldr.lib; do x=$(lib $l /1.15/); LIBS+=("$x"); done
for l in vhfkm.lib ntoskrnl.lib hal.lib bufferoverflowfastfailk.lib libcntpr.lib; do x=$(lib $l); LIBS+=("$x"); done
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:FxDriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /OUT:out/tb520pogo.sys "${OBJ[@]}" "${LIBS[@]}"
cp "$S/tb520pogo.inf" out/
ls -l out/tb520pogo.sys out/tb520pogo.inf; sha256sum out/tb520pogo.sys
