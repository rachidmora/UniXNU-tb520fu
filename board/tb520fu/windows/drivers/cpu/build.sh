#!/bin/bash
# Builds the CPU power package on the VPS: folder $OUT, to be copied to the installed Windows. NOT YET RUN ON THE TABLET.
# Source: TB710FU-WOA drivers/tb710pep at a fixed commit (same SoC; it reads the core numbers from the CPU itself).
# It lets Windows scale the CPU and L3 clocks and cap them when hot. Run ../tb520pogo/build.sh and sign.sh once before.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}; OUT=${OUT:-$HOME/tb/win/tb520cpu}
COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
[ -f "$WORK/wdk/.ready" ] && [ -d "$WORK/src/.git" ] || { echo "run ../tb520pogo/build.sh first" >&2; exit 1; }
git -C "$WORK/src" checkout -qf "$COMMIT" -- drivers/tb710pep
umask 022
T=$(mktemp -d "$WORK/cpu.XXXXXX"); S="$WORK/src/drivers/tb710pep"
trap 'rm -rf "$T"' EXIT
lib() { find "$WORK/wdk" -type f -iname "$1" -ipath "*arm64*" -print -quit; }
LIBS=(); for l in ntoskrnl.lib hal.lib; do
  x=$(lib $l); [ -n "$x" ] || { echo "$l not found in $WORK/wdk" >&2; exit 1; }; LIBS+=("$x")
done
# Their CPU names are long (\_SB.SYSM.CLUS.CPU0); ours are \_SB.CPU0, one character under their minimum length.
python3 -I - "$S/pep_logic.h" <<'PY'
import sys
s = open(sys.argv[1], 'rb').read()
old = b'charCount < 10u'
assert s.count(old) == 1, 'pep_logic.h changed'
open(sys.argv[1], 'wb').write(s.replace(old, b'charCount < 9u'))
PY
clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -fno-exceptions \
  -mno-outline-atomics -mgeneral-regs-only -c "$S/tb710pep.c" -o "$T/tb710pep.obj"
mkdir "$T/pkg"
lld-link /DRIVER /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/tb710pep.sys" "$T/tb710pep.obj" "${LIBS[@]}"
# Their install script signs inside Windows. Changed: Windows may start with an old clock, so the certificate begins in 2024.
python3 -I - "$S/install_pep.ps1" "$T/pkg/install_pep.ps1" <<'PY'
import sys
s = open(sys.argv[1], 'rb').read()
old = b'-NotAfter (Get-Date).AddYears(10)'
assert s.count(old) == 1, 'install_pep.ps1 changed'
open(sys.argv[2], 'wb').write(s.replace(old, b"-NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')"))
PY
for f in TEST-CPU KEEP-CPU REMOVE-CPU; do sed 's/\r$//; s/$/\r/' "$HERE/$f.cmd" > "$T/pkg/$f.cmd"; done
[ ! -e "$OUT" ] || mv "$OUT" "$OUT.old-$(date +%H%M%S)"
mv "$T/pkg" "$OUT"
ls -l "$OUT"; sha256sum "$OUT/tb710pep.sys"
