#!/bin/bash
# Builds the Wi-Fi package for the installed Windows on the VPS: folder $OUT, ready for windows/add-files.py on the tablet.
#   tb710wcn   interrupt bridge, unchanged source of TB710FU-WOA (MIT) at a fixed commit
#   qcwlan     Qualcomm's own driver 1.0.4478.2200, changed locally by TB710FU-WOA's patch_qcwlan.py
# DELL= is the folder "qcwlanhmt8380" unpacked from Dell's package DTKVM (1.0.4478.2200_A11). It is Qualcomm's/Dell's property:
# never commit or publish it, nor the package made from it. Run ../tb520pogo/build.sh and sign.sh once before.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}; KEYDIR=${KEYDIR:-$HOME/tb/win/testkey}; DELL=${DELL:-$HOME/tb/win/wifi-dell/qcwlanhmt8380}
OUT=${OUT:-$HOME/tb/win/tb520wifi}; GC="$WORK/generate-cat-file"
COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
SYS=f59d9e98bb736ccd78aa4ebd569616456fa0f09bf345a7b1002b0105693aeeef
INF=3141acb9146b3dcff0a01f09a5b4abc6cd8c272725f30c6e997d3c6a415d3bbb
for t in clang lld-link llvm-objdump osslsigncode openssl python3 git; do command -v $t >/dev/null || { echo "missing $t: apt install clang lld llvm osslsigncode openssl python3 git" >&2; exit 1; }; done
[ -f "$WORK/wdk/.ready" ] && [ -d "$WORK/src/.git" ] && [ -x "$GC/generate-cat-file" ] && [ -f "$KEYDIR/cert.pem" ] || { echo "run ../tb520pogo/build.sh and ../tb520pogo/sign.sh first" >&2; exit 1; }
printf '%s  %s\n' "$SYS" "$DELL/qcwlanhmt8380.sys" "$INF" "$DELL/qcwlanhmt8380.inf" | sha256sum -c

git -C "$WORK/src" checkout -qf "$COMMIT" -- drivers/tb710wcn drivers/tb710keys drivers/tb710touch/wdm_arm64.h
umask 022
T=$(mktemp -d "$WORK/wifi.XXXXXX"); S="$WORK/src/drivers/tb710wcn"
mkdir -p "$T/work/woa-drivers/wcn7850/orig" "$T/pkg/tb710wcn"
cp -r "$DELL" "$T/work/woa-drivers/wcn7850/orig/hmt"
(cd "$T" && python3 "$S/patch_qcwlan.py" > patch.log) || { tail -5 "$T/patch.log" >&2; exit 1; }
grep -c '\[PATCH\]' "$T/patch.log" | sed 's/$/ places changed in the Wi-Fi driver, each one compared with the expected original first/'
mv "$T/work/woa-drivers/wcn7850/out/qcwlan" "$T/pkg/qcwlan"

clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector \
  -mno-outline-atomics -mgeneral-regs-only -c "$S/tb710wcn.c" -o "$T/tb710wcn.obj"
NT=$(find "$WORK/wdk" -type f -iname ntoskrnl.lib -ipath "*arm64*" -print -quit); [ -n "$NT" ]
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/tb710wcn/tb710wcn.sys" "$T/tb710wcn.obj" "$NT"
cp "$S/tb710wcn.inf" "$T/pkg/tb710wcn/"

# Power and volume keys: the TB520FU uses the same PMIC pins as the TB710FU (devicetree: PM8550 GPIO6, PMK8550 PON), source unchanged.
# Its own install script signs inside Windows. Changed: the second device (volume keys) is also created when the ACPI one exists.
K="$WORK/src/drivers/tb710keys"; mkdir -p "$T/pkg/keys"
clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -fno-exceptions \
  -mno-outline-atomics -mgeneral-regs-only -c "$K/tb710keys.c" -o "$T/tb710keys.obj"
HC=$(find "$WORK/wdk" -type f -iname hidclass.lib -ipath "*arm64*" -print -quit); [ -n "$HC" ]
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/keys/tb710keys.sys" "$T/tb710keys.obj" "$NT" "$HC"
cp "$K/tb710keys.inf" "$T/pkg/keys/"
python3 -I - "$K/install_keys.ps1" "$T/pkg/keys/install_keys.ps1" <<'PY'
import sys
data = open(sys.argv[1], 'rb').read()
old = b'} elseif (-not $existing) {'
assert data.count(old) == 1, 'install_keys.ps1 changed'
open(sys.argv[2], 'wb').write(data.replace(old, b'}\r\nif (-not $existing) {'))
PY

sign() { osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$1" -out "$2" >/dev/null; }
package() { # folder, name, hardware id
  sign "$1/$2.sys" "$T/signed.sys"; mv "$T/signed.sys" "$1/$2.sys"
  (cd "$1" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h "$3" -o "$T/unsigned.cat" $(ls))
  sign "$T/unsigned.cat" "$1/$2.cat"; rm -f "$T/unsigned.cat"
}
package "$T/pkg/tb710wcn" tb710wcn TBI0001
package "$T/pkg/qcwlan" qcwlanhmt8380 VEN_17CB
openssl x509 -in "$KEYDIR/cert.pem" -outform DER -out "$T/pkg/tb520.cer"
for f in INSTALL-WIFI.cmd install-wifi.ps1; do sed 's/\r$//; s/$/\r/' "$HERE/$f" | sed "s/@BUILT@/$(date -u +%Y-%m-%dT%H:%M:%S)/" > "$T/pkg/$f"; done
chmod -R u=rwX,go=rX "$T/pkg"
[ ! -e "$OUT" ] || mv "$OUT" "$OUT.old-$(date +%H%M%S)"
mv "$T/pkg" "$OUT"
rm -rf "$T"
du -sh "$OUT"; ls "$OUT" "$OUT/tb710wcn"; (cd "$OUT" && sha256sum tb710wcn/* qcwlan/qcwlanhmt8380.*)
