#!/bin/bash
# Builds tb520touch.sys (touchscreen driver for Windows) on the VPS. Source: TB710FU-WOA (MIT) at a fixed commit plus
# tb520touch.patch. Run ../tb520pogo/build.sh once before: it fetches the source and Microsoft's ARM64 kernel libraries.
# FW= is the touch firmware from your own tablet (/lib/firmware/qcom/sm8650/lenovo/tb520fu/novatek_ts_fw.bin).
# It becomes part of the .sys. It is Lenovo's/Novatek's property: never commit or publish it or the built driver.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}; FW=${FW:-$HOME/tb/win/novatek_ts_fw.bin}
COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
[ -f "$FW" ] || { echo "missing touch firmware: $FW" >&2; exit 1; }
[ -f "$WORK/wdk/.ready" ] && [ -d "$WORK/src/.git" ] || { echo "run ../tb520pogo/build.sh first" >&2; exit 1; }
python3 -I - "$FW" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
assert 0x1000 < len(d) < 0x100000, 'unexpected firmware size'
end, = struct.unpack_from('<I', d)
assert 0x30 <= end <= len(d), 'not a Novatek firmware file'
print('touch firmware', len(d), 'bytes, header', hex(end), 'cascade', d[0x20] >> 1 & 1)
PY
cd "$WORK"; mkdir -p out
git -C src checkout -qf "$COMMIT" -- drivers/tb710touch
rm -rf build-touch; mkdir -p build-touch/drivers; cp -r src/drivers/tb710touch build-touch/drivers/
patch -d build-touch --batch --forward -p1 -i "$HERE/tb520touch.patch" >/dev/null
S=build-touch/drivers/tb710touch
python3 -I "$S/gen_nvt_fw_blob.py" "$FW" "$S/nvt_fw_blob.h" >/dev/null
clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector \
  -mno-outline-atomics -mgeneral-regs-only -c "$S/tb710touch.c" -o out/tb520touch.obj
lib() { find wdk -type f -iname "$1" -ipath "*arm64*" -print -quit | grep . || { echo "library not found: $1" >&2; exit 1; }; }
NT=$(lib ntoskrnl.lib); HC=$(lib hidclass.lib); HAL=$(lib hal.lib)
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /OPT:REF /OPT:ICF /OUT:out/tb520touch.sys out/tb520touch.obj "$NT" "$HC" "$HAL"
cp "$S/tb520touch.inf" out/
rm -rf build-touch out/tb520touch.obj
ls -l out/tb520touch.sys out/tb520touch.inf
