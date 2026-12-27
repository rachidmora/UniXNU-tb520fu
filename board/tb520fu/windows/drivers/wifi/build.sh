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

git -C "$WORK/src" checkout -qf "$COMMIT" -- drivers/tb710wcn drivers/tb710keys drivers/tb710touch/wdm_arm64.h drivers/tb710bt drivers/tb710bl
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
HAL=$(find "$WORK/wdk" -type f -iname hal.lib -ipath "*arm64*" -print -quit); [ -n "$HAL" ]
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/tb710wcn/tb710wcn.sys" "$T/tb710wcn.obj" "$NT" "$HAL"
cp "$S/tb710wcn.inf" "$T/pkg/tb710wcn/"

# Power and volume keys: the TB520FU uses the same PMIC pins as the TB710FU (devicetree: PM8550 GPIO6, PMK8550 PON), source unchanged.
# Its own install script signs inside Windows. Changed: the second device (volume keys) is also created when the ACPI one exists.
K="$WORK/src/drivers/tb710keys"; mkdir -p "$T/pkg/keys"
clang --target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -fno-exceptions \
  -mno-outline-atomics -mgeneral-regs-only -c "$K/tb710keys.c" -o "$T/tb710keys.obj"
HC=$(find "$WORK/wdk" -type f -iname hidclass.lib -ipath "*arm64*" -print -quit); [ -n "$HC" ]
lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro \
  /RELEASE /OPT:REF /OPT:ICF /OUT:"$T/pkg/keys/tb710keys.sys" "$T/tb710keys.obj" "$NT" "$HC" "$HAL"
cp "$K/tb710keys.inf" "$T/pkg/keys/"
python3 -I - "$K/install_keys.ps1" "$T/pkg/keys/install_keys.ps1" <<'PY'
import sys
data = open(sys.argv[1], 'rb').read()
old = b'} elseif (-not $existing) {'
assert data.count(old) == 1, 'install_keys.ps1 changed'
data = data.replace(old, b'}\r\nif (-not $existing) {')
cert = b'-NotAfter (Get-Date).AddYears(10)'
assert data.count(cert) == 1, 'install_keys.ps1 changed'
# Windows starts in 2024 here: a certificate that begins later would not be valid at the next start.
open(sys.argv[2], 'wb').write(data.replace(cert, b"-NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')"))
PY

CFLAGS="--target=aarch64-pc-windows-msvc -std=c11 -O2 -Wall -Wextra -Werror -ffreestanding -fno-stack-protector -fno-exceptions -mno-outline-atomics -mgeneral-regs-only"
link() { lld-link /DRIVER:WDM /SUBSYSTEM:NATIVE,10.0 /ENTRY:DriverEntry /NODEFAULTLIB /MACHINE:ARM64 /DYNAMICBASE /TSAWARE:NO /Brepro /RELEASE /OPT:REF /OPT:ICF /OUT:"$1" "$2" "$NT" "$HAL"; }

# Screen brightness: its own double-click installer, because it sits under the monitor device.
B="$WORK/src/drivers/tb710bl"; mkdir -p "$T/pkg/bl"
python3 -I "$HERE/port_bl.py" "$B/tb710bl.c" "$T/tb520bl.c"; cp "$B/wdm_bl.h" "$T/"
clang $CFLAGS -c "$T/tb520bl.c" -o "$T/tb710bl.obj"
link "$T/pkg/bl/tb710bl.sys" "$T/tb710bl.obj"
python3 -I - "$B/install_bl.ps1" "$T/pkg/bl/install_bl.ps1" <<'PY'
import sys
s = open(sys.argv[1], 'rb').read()
def sub(old, new):
    global s
    assert s.count(old) == 1, ('install_bl.ps1 changed', old)
    s = s.replace(old, new)
sub(b"$MonitorInstance = 'DISPLAY\\DEFAULT_MONITOR\\1&8713bca&0&UID0'",
    b"$MonitorInstance = (Get-PnpDevice -PresentOnly -Class Monitor | Select-Object -First 1).InstanceId\r\nif (-not $MonitorInstance) { throw 'no monitor device' }")
sub(b'-NotAfter (Get-Date).AddYears(10)', b"-NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')")
open(sys.argv[2], 'wb').write(s.replace(b'(Dual SY7758)', b'(TB520FU, dual KTZ8866)'))
PY

# Bluetooth: only with the tablet's own firmware files in $FW (copied there from the tablet's /lib/firmware).
FW=${FW:-$HOME/tb/win/fw}
fwfile() { # name, destination
  local f; f=$(find "$FW" \( -name "$1" -o -name "$1.zst" -o -name "$1.xz" \) -print -quit 2>/dev/null); [ -n "$f" ] || return 1
  case "$f" in *.zst) zstd -dqf "$f" -o "$2";; *.xz) xz -dc "$f" > "$2";; *) cp "$f" "$2";; esac
}
mkdir -p "$T/pkg/bt/fw"
if fwfile hmtbtfw20.tlv "$T/pkg/bt/fw/hmtbtfw20.tlv" && fwfile hmtnv20_Lapis.bin "$T/pkg/bt/fw/hmtnv20.bin"; then
  K2="$WORK/src/drivers/tb710bt"
  sed 's|"../../woa-drivers/tb710touch/wdm_arm64.h"|"../tb710touch/wdm_arm64.h"|' "$K2/tb710bt.c" > "$K2/tb520bt.c"
  python3 -I "$HERE/port_bt.py" "$K2/tb520bt.c"
  clang $CFLAGS -c "$K2/tb520bt.c" -o "$T/tb710bt.obj"; rm "$K2/tb520bt.c"
  link "$T/pkg/bt/tb710bt.sys" "$T/tb710bt.obj"
  sed 's|^DriverVer *=.*|DriverVer   = 12/27/2026,1.0.0.11|' "$K2/tb710bt.inf" > "$T/pkg/bt/tb710bt.inf"
  sed 's/\r$//; s/$/\r/' "$HERE/INSTALL-BT.cmd" > "$T/pkg/bt/INSTALL-BT.cmd"
  python3 -I - "$K2/install_bt.ps1" "$T/pkg/bt/install_bt.ps1" <<'PY'
import sys
s = open(sys.argv[1], 'rb').read()
def sub(old, new):
    global s
    assert s.count(old) == 1, ('install_bt.ps1 changed', old)
    s = s.replace(old, new)
sub(b"$Src      = 'C:\\w\\tb710bt'", b'$Src      = $PSScriptRoot')
# The TB710FU had this certificate already; here it is made on first use.
sub(b"""if (-not $cert) { Write-Error "signing certificate '$CertDn' not found in LocalMachine\\My"; exit 1 }""",
    b"""if (-not $cert) {\r
    $cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject $CertDn -CertStoreLocation Cert:\\LocalMachine\\My -NotBefore ([datetime]'2024-01-01') -NotAfter ([datetime]'2036-12-31')\r
    $cer = Join-Path $env:TEMP 'tb520bt.cer'\r
    Export-Certificate -Cert $cert -FilePath $cer -Force | Out-Null\r
    foreach ($s in 'Root', 'TrustedPublisher') { certutil.exe -f -addstore $s $cer | Out-Null }\r
}""")
open(sys.argv[2], 'wb').write(s)
PY
else
  rm -rf "$T/pkg/bt"; echo "NOTE: no Bluetooth firmware in $FW, Bluetooth left out" >&2
fi

sign() { osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$1" -out "$2" >/dev/null; }
package() { # folder, name, hardware id
  sign "$1/$2.sys" "$T/signed.sys"; mv "$T/signed.sys" "$1/$2.sys"
  (cd "$1" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h "$3" -o "$T/unsigned.cat" $(ls))
  sign "$T/unsigned.cat" "$1/$2.cat"; rm -f "$T/unsigned.cat"
}
package "$T/pkg/tb710wcn" tb710wcn TBI0001
package "$T/pkg/qcwlan" qcwlanhmt8380 VEN_17CB
openssl x509 -in "$KEYDIR/cert.pem" -outform DER -out "$T/pkg/tb520.cer"
for f in INSTALL-WIFI.cmd install-wifi.ps1 INSTALL-BRIGHTNESS.cmd; do sed 's/\r$//; s/$/\r/' "$HERE/$f" | sed "s/@BUILT@/$(date -u +%Y-%m-%dT%H:%M:%S)/" > "$T/pkg/$f"; done
chmod -R u=rwX,go=rX "$T/pkg"
[ ! -e "$OUT" ] || mv "$OUT" "$OUT.old-$(date +%H%M%S)"
mv "$T/pkg" "$OUT"
rm -rf "$T"
du -sh "$OUT"; ls "$OUT" "$OUT/tb710wcn"; (cd "$OUT" && sha256sum tb710wcn/* qcwlan/qcwlanhmt8380.*)
