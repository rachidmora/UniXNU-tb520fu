#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Builds the first-stage GPU package for the installed Windows. Source: TB710FU-WOA's tb710gpu (AGPL-3.0) at a fixed commit,
# changed by port_gpu.py. Run ../tb520pogo/build.sh once before (it fetches the WDK). On the VPS also ../tb520pogo/sign.sh.
# NO_SIGN=1 only compiles and links (used on GitHub).
# FW= holds the tablet's own gen70900_sqe.fw, gmu_gen70900.bin and gen70900_zap.mbn (Lenovo/Qualcomm files: never publish
# them or the package made from them).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK=${WORK:-$HOME/tb/win/drv}; KEYDIR=${KEYDIR:-$HOME/tb/win/testkey}; FW=${FW:-$HOME/tb/win/fw}
OUT=${OUT:-$HOME/tb/win/tb520gpu}; GC="$WORK/generate-cat-file"
# UMD= folder with the user-mode drivers from GitHub (artifact tb520fu-umd); without it only the kernel driver is packaged
UMD=${UMD:-}; UMDFILES=()
[ -z "$UMD" ] || UMDFILES=(adreno740_d3d11umd.dll vulkan_freedreno.dll freedreno_icd.aarch64.json)
COMMIT=8fa14c359f61d23d89373e99fcbf7c0a1309e008
[ -f "$WORK/wdk/.ready" ] && [ -f "$WORK/vfs.json" ] && [ -d "$WORK/src/.git" ] || { echo "run ../tb520pogo/build.sh first" >&2; exit 1; }
git -C "$WORK/src" checkout -qf "$COMMIT" -- drivers/tb710gpu
umask 022
T=$(mktemp -d "$WORK/gpu.XXXXXX")
for n in "${UMDFILES[@]}"; do [ -f "$UMD/$n" ] || { echo "$UMD/$n is missing" >&2; exit 1; }; done
WITH_UMD=${UMD:+1} python3 -I "$HERE/port_gpu.py" "$WORK/src/drivers/tb710gpu" "$T/s"

inc() { find "$WORK/wdk" -type d -ipath "*/include/$1" -print; }
INC=(); for d in '10.0.*/km/crt' '10.0.*/km' '10.0.*/shared'; do
  found=$(inc "$d"); [ -n "$found" ] || { echo "WDK folder not found: $d" >&2; exit 1; }
  while read -r x; do INC+=(-isystem "$x"); done <<< "$found"
done
lib() { find "$WORK/wdk" -type f -iname "$1" -ipath "*arm64*" -print -quit | grep . || { echo "library not found: $1" >&2; exit 1; }; }
CFLAGS=(--target=aarch64-pc-windows-msvc -fms-extensions -fms-compatibility -fms-compatibility-version=19.38
  -D_ARM64_ -DARM64 -D_WIN64 -D_KERNEL_MODE -DNTDDI_VERSION=0x0A00000F -DPOOL_ZERO_DOWN_LEVEL_SUPPORT=1
  -ffreestanding -fno-builtin -fno-stack-protector -mno-stack-arg-probe -O2 -w
  -ivfsoverlay "$WORK/vfs.json" -I"$T/s/src" -I"$T/s" "${INC[@]}")
OBJ=()
for f in a740_sched ddi disp eng hw log msm; do
  echo "[CC] $f.c"; clang "${CFLAGS[@]}" -c "$T/s/src/$f.c" -o "$T/$f.obj"; OBJ+=("$T/$f.obj")
done
clang --target=aarch64-pc-windows-msvc -c "$T/s/src/smc_arm64.S" -o "$T/smc.obj"
LIBS=(); for l in ntoskrnl.lib hal.lib displib.lib libcntpr.lib bufferoverflowfastfailk.lib; do x=$(lib $l); LIBS+=("$x"); done
lld-link /DRIVER /SUBSYSTEM:NATIVE,10.00 /OSVERSION:10.0 /DYNAMICBASE /HIGHENTROPYVA /NXCOMPAT /TSAWARE:NO /INTEGRITYCHECK \
  /INCREMENTAL:NO /MERGE:.rdata=.text /ENTRY:GsDriverEntry /MACHINE:ARM64 /Brepro /OUT:"$T/Adreno750.sys" "${OBJ[@]}" "$T/smc.obj" "${LIBS[@]}"
ls -l "$T/Adreno750.sys"
if [ "${NO_SIGN:-}" = 1 ]; then rm -rf "$T"; echo "compiled and linked"; exit 0; fi

mkdir -p "$T/pkg/drv" "$T/pkg/fw"
cp "$T/Adreno750.sys" "$T/s/Adreno750.inf" "$T/pkg/drv/"
for n in "${UMDFILES[@]}"; do cp "$UMD/$n" "$T/pkg/drv/"; done
for n in gen70900_sqe.fw gmu_gen70900.bin gen70900_zap.mbn; do
  # the zap file is signed per device: take the tablet's own one first
  f=$(find "$FW" -path "*tb520fu*" \( -name "$n" -o -name "$n.zst" -o -name "$n.xz" \) -print -quit)
  [ -n "$f" ] || f=$(find "$FW" \( -name "$n" -o -name "$n.zst" -o -name "$n.xz" \) -print -quit)
  [ -n "$f" ] || { echo "firmware $n not found in $FW" >&2; exit 1; }
  case "$f" in *.zst) zstd -dqf "$f" -o "$T/pkg/fw/$n";; *.xz) xz -dc "$f" > "$T/pkg/fw/$n";; *) cp "$f" "$T/pkg/fw/$n";; esac
  echo "firmware $n from ${f#"$FW"/}"
done
sign() { osslsigncode sign -h sha256 -certs "$KEYDIR/cert.pem" -key "$KEYDIR/key.pem" -in "$1" -out "$2" >/dev/null; }
sign "$T/pkg/drv/Adreno750.sys" "$T/signed.sys"; mv "$T/signed.sys" "$T/pkg/drv/Adreno750.sys"
(cd "$T/pkg/drv" && "$GC/gencat.sh" -T "$(date -u +%y%m%d%H%M%SZ)" -O _v100_ARM64_24H2 -A 2:10.0 -h 'ACPI\TB710GPU' -o "$T/unsigned.cat" Adreno750.sys Adreno750.inf "${UMDFILES[@]}")
sign "$T/unsigned.cat" "$T/pkg/drv/Adreno750.cat"
openssl x509 -in "$KEYDIR/cert.pem" -outform DER -out "$T/pkg/tb520.cer"
for f in INSTALL-GPU.cmd install-gpu.ps1; do sed 's/\r$//; s/$/\r/' "$HERE/$f" | sed "s/@BUILT@/$(date -u +%Y-%m-%dT%H:%M:%S)/" > "$T/pkg/$f"; done
chmod -R u=rwX,go=rX "$T/pkg"
[ ! -e "$OUT" ] || mv "$OUT" "$OUT.old-$(date +%H%M%S)"
mv "$T/pkg" "$OUT"; rm -rf "$T"
du -sh "$OUT"; ls "$OUT" "$OUT/drv" "$OUT/fw"
