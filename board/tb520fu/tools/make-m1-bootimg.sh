#!/bin/bash
# Milestone 1: build a TB520FU boot image that carries the macOS payload as its ramdisk.
# Nothing is flashed. Test the result with `fastboot boot <out.img>` only.
#
# Needs on the VPS: mtools, dosfstools (mkfs.fat), python3, TianoCompress (built by
# the Mu-Silicium/EDK2 build), and AOSP mkbootimg.py + unpack_bootimg.py.
#
# usage:
#   KERNEL=~/tb/kart/tb710fu-prelink-<run>/kernel/kernel.macho \
#   ADT=~/tb/tb520fu.adt \
#   MUIMG=~/tb/mu/Mu-tb520fu-<...>.img \
#   UNIXNU=~/tb/UniXNU \
#   bash make-m1-bootimg.sh
#
# optional: OUT (default ~/tb/m1/boot-m1.img), FAT_MIB (default 176), EXTRA_ARGS
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
: "${KERNEL:?set KERNEL to kernel.macho}"
: "${ADT:?set ADT to the tb520fu .adt}"
: "${MUIMG:?set MUIMG to the Mu-tb520fu-*.img from build-on-vps.sh ramdisk}"
: "${UNIXNU:?set UNIXNU to the UniXNU framework checkout (scripts/unixnu/ramdisk.py)}"
OUT=${OUT:-$HOME/tb/m1/boot-m1.img}
FAT_MIB=${FAT_MIB:-176}
WORK=$(dirname "$OUT")/work
EXTRA_ARGS=${EXTRA_ARGS:-}

for t in mformat mcopy mmd mkfs.fat python3; do
  command -v "$t" >/dev/null || { echo "missing tool: $t (apt install mtools dosfstools)" >&2; exit 1; }
done
for f in "$KERNEL" "$ADT" "$MUIMG" "$UNIXNU/scripts/unixnu/ramdisk.py"; do
  [ -f "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done

# AOSP boot image tools (from the GKI checkout already used for the Linux boot image)
find_tool() { find "$HOME/tb" -name "$1" -path '*mkbootimg*' 2>/dev/null | head -1; }
MKBOOTIMG=${MKBOOTIMG:-$(find_tool mkbootimg.py)}
UNPACK=${UNPACK:-$(find_tool unpack_bootimg.py)}
[ -n "$MKBOOTIMG" ] && [ -n "$UNPACK" ] || { echo "mkbootimg.py / unpack_bootimg.py not found under ~/tb (set MKBOOTIMG / UNPACK)" >&2; exit 1; }

# TianoCompress from the Mu/EDK2 BaseTools build
TIANO=${TIANO:-$(find "$HOME/tb" -name TianoCompress -type f -perm -u+x 2>/dev/null | head -1)}
[ -n "$TIANO" ] || { echo "TianoCompress not found under ~/tb (set TIANO)" >&2; exit 1; }
export PATH="$(dirname "$TIANO"):$PATH"

rm -rf "$WORK"; mkdir -p "$WORK/stage/EFI/UniXNU/Payloads" "$(dirname "$OUT")"

# Boot arguments for the first test: minimal, verbose, no TB710FU display code
# (tb710fu-gop is NOT set), no native UFS root (no storage driver is active yet).
ARGS="-v debug=0x14e serial=3 kt_fixed_zones=120 -no_slto_panic use_contiguous_hint=0 smp=1 no-lc=1 timebase-hz=24000000 kc-segment-release=0 disable-watchdogd=1 vm_compression_limit=524288 armcpu-edge=1 armcpu-spi-ipi=1 armcpu-self-ipi=1 tb710fu-cdc=1 vc-text=1 $EXTRA_ARGS"

cat > "$WORK/stage/EFI/UniXNU/unixnu.toml" <<EOF
version = 1
[boot]
timeout = 1
default = "xnu"
[kits]
autoload = false
[[entry]]
id = "xnu"
title = "Boot TB520FU (milestone 1)"
type = "xnu"
path = "Payloads/kernel.macho"
args = "$ARGS"
[[entry]]
id = "reset"
title = "Restart"
type = "action"
action = "reset"
[[entry]]
id = "shutdown"
title = "Power off"
type = "action"
action = "shutdown"
EOF
cp "$KERNEL" "$WORK/stage/EFI/UniXNU/Payloads/kernel.macho"
cp "$ADT" "$WORK/stage/EFI/UniXNU/Payloads/kernel.macho.adt"

# FAT32 volume. 512-byte clusters keep it above the 65,525-cluster FAT32 floor.
FAT="$WORK/payload.fat"
truncate -s "${FAT_MIB}M" "$FAT"
mkfs.fat -F 32 -s 1 -S 512 -n UNIXNUESP "$FAT" >/dev/null
export MTOOLS_SKIP_CHECK=1
mmd -i "$FAT" ::/EFI ::/EFI/UniXNU ::/EFI/UniXNU/Payloads
mcopy -i "$FAT" "$WORK/stage/EFI/UniXNU/unixnu.toml" ::/EFI/UniXNU/unixnu.toml
mcopy -i "$FAT" "$WORK/stage/EFI/UniXNU/Payloads/kernel.macho" ::/EFI/UniXNU/Payloads/kernel.macho
mcopy -i "$FAT" "$WORK/stage/EFI/UniXNU/Payloads/kernel.macho.adt" ::/EFI/UniXNU/Payloads/kernel.macho.adt
if [ -x "$HERE/../../../tools/check_payload_fat.py" ] || [ -f "$HERE/../../../tools/check_payload_fat.py" ]; then
  python3 -I "$HERE/../../../tools/check_payload_fat.py" "$FAT" || { echo "FAT geometry check failed" >&2; exit 1; }
fi

# Pack with the framework's chunked UNXNFAT1 encoder
python3 -I - "$UNIXNU" "$FAT" "$WORK/payload.packed" <<'PY'
import sys
from pathlib import Path
root = Path(sys.argv[1]).resolve()
sys.path.insert(0, str(root / 'scripts'))
from unixnu import ramdisk
ramdisk.encode(sys.argv[2], sys.argv[3], root)
print('packed', Path(sys.argv[3]).stat().st_size, 'bytes')
PY
PACKED=$(stat -c %s "$WORK/payload.packed")
[ "$PACKED" -le 199229440 ] || { echo "packed payload $PACKED B exceeds the 199,229,440 B ramdisk cap" >&2; exit 1; }

# Re-pack the UEFI boot image with our payload as its ramdisk
python3 "$UNPACK" --boot_img "$MUIMG" --out "$WORK/mu" --format=mkbootimg > "$WORK/mu.args"
ARGS_MK=$(sed -E 's# --ramdisk [^ ]+##' "$WORK/mu.args")
# shellcheck disable=SC2086
python3 "$MKBOOTIMG" $ARGS_MK --ramdisk "$WORK/payload.packed" -o "$OUT"

echo
echo "boot image : $OUT ($(stat -c %s "$OUT") bytes)"
echo "sha256     : $(sha256sum "$OUT" | cut -c1-16)"
echo "boot args  : $ARGS"
echo
echo "Test (writes nothing):  fastboot boot $OUT"
