#!/bin/bash
# Builds the battery package on the VPS: folder $OUT, to be copied to the installed Windows. NOT YET RUN ON THE TABLET.
# Source: TB710FU-WOA drivers/tb710batt at a fixed commit, changed by port_batt.py. Needs the ADSP started by the
# windows-adsp UEFI image. Run ../tb520pogo/build.sh and sign.sh once before.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}; KEYDIR=${KEYDIR:-$HOME/tb/win/testkey}; OUT=${OUT:-$HOME/tb/win/tb520batt}
GC="$WORK/generate-cat-file"; COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
[ -f "$WORK/wdk/.ready" ] && [ -d "$WORK/src/.git" ] && [ -x "$GC/generate-cat-file" ] && [ -f "$KEYDIR/cert.pem" ] || { echo "run ../tb520pogo/build.sh and ../tb520pogo/sign.sh first" >&2; exit 1; }
git -C "$WORK/src" checkout -qf "$COMMIT" -- drivers/tb710batt
umask 022
T=$(mktemp -d "$WORK/batt.XXXXXX"); S="$WORK/src/drivers/tb710batt"
trap 'rm -rf "$T"; rm -f "$S/tb520batt.c"' EXIT
python3 -I "$HERE/port_batt.py" "$S/tb710batt.c" "$S/tb520batt.c"
lib() { find "$WORK/wdk" -type f -iname "$1" -ipath "*arm64*" -print -quit; }
LIBS=(); for l in ntoskrnl.lib hal.lib battc.lib wdmsec.lib bufferoverflowfastfailk.lib; do
  x=$(lib $l); [ -n "$x" ] || { echo "$l not found in $WORK/wdk" >&2; exit 1; }; LIBS+=("$x")
done
clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -fno-exceptions \
  -mno-outline-atomics -mgeneral-regs-only -c "$S/tb520batt.c" -o "$T/tb710batt.obj"
# wdmsec.lib was built with stack checks. Find the kernel library that holds their helper functions.
COOKIE=
while IFS= read -r f; do
  if llvm-nm --defined-only "$f" 2>/dev/null | grep -E ' [Tt] __security_push_cookie$' >/dev/null; then COOKIE=$f; break; fi
done < <(find "$WORK/wdk" -type f -iname '*.lib' -ipath '*arm64*' | sort)
[ -n "$COOKIE" ] || { echo "no library in $WORK/wdk has __security_push_cookie" >&2; exit 1; }
echo "stack check helpers: ${COOKIE#$WORK/wdk/}"
LIBS+=("$COOKIE")
mkdir "$T/pkg"
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/tb710batt.sys" "$T/tb710batt.obj" "${LIBS[@]}"
cp "$S/tb710batt.inf" "$T/pkg/"
# Their install script signs inside Windows. Changed: Windows starts in 2024 here, so the certificate must begin before that.
python3 -I - "$S/install_batt.ps1" "$T/pkg/install_batt.ps1" <<'PY'
import sys
s = open(sys.argv[1], 'rb').read()
old = b'-NotAfter (Get-Date).AddYears(10)'
assert s.count(old) == 1, 'install_batt.ps1 changed'
open(sys.argv[2], 'wb').write(s.replace(old, b"-NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')"))
PY
sed 's/\r$//; s/$/\r/' "$HERE/INSTALL-BATTERY.cmd" > "$T/pkg/INSTALL-BATTERY.cmd"
[ ! -e "$OUT" ] || mv "$OUT" "$OUT.old-$(date +%H%M%S)"
mv "$T/pkg" "$OUT"
ls -l "$OUT"; sha256sum "$OUT/tb710batt.sys"
