#!/bin/bash
# Milestone 1 through U-Boot: puts the macOS kernel payload into a GPT disk image. uboot-uefi.img (U-Boot + UEFI) loads that image
# from the Linux partition into RAM, the same way it loads the Windows PE image. Writes no partition and deletes nothing.
# Input: the FAT volume that make-m1-bootimg.sh leaves in ~/tb/m1/work/payload.fat (unixnu.toml, kernel.macho, kernel.macho.adt).
# usage: bash make-macos-disk.sh          optional: FAT, OUT, EXTRA_ARGS (added to the kernel arguments)
set -euo pipefail
FAT=${FAT:-$HOME/tb/m1/work/payload.fat}; OUT=${OUT:-$HOME/tb/m1/macos.img}; EXTRA_ARGS=${EXTRA_ARGS:-}
for t in mtype mcopy sfdisk python3; do command -v $t >/dev/null || { echo "missing $t: apt install mtools fdisk" >&2; exit 1; }; done
[ -f "$FAT" ] || { echo "missing $FAT: run make-m1-bootimg.sh first" >&2; exit 1; }
export MTOOLS_SKIP_CHECK=1
SIZE=$(stat -c %s "$FAT")
[ $((SIZE % 1048576)) = 0 ] && [ "$SIZE" -le $((0x5fe00000)) ] || { echo "unexpected FAT size $SIZE" >&2; exit 1; }
mkdir -p "$(dirname "$OUT")"
TOML="$OUT.toml"
truncate -s 0 "$OUT"; truncate -s $((SIZE + 2097152)) "$OUT"
printf 'label: gpt\nstart=2048, size=%d, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name=UNIXNU\n' $((SIZE / 512)) | sfdisk -q "$OUT"
dd if="$FAT" of="$OUT" bs=1M seek=1 conv=notrunc status=none
V="$OUT@@1M"
mtype -i "$V" ::/EFI/UniXNU/unixnu.toml > "$TOML"
python3 -I - "$TOML" "$EXTRA_ARGS" <<'PY'
import re, sys, tomllib
s = open(sys.argv[1]).read()
s, n = re.subn(r'(?m)^timeout = \d+', 'timeout = 10', s); assert n == 1
if sys.argv[2]:
    assert '"' not in sys.argv[2]
    s, n = re.subn(r'(?m)^args = "(.*)"$', lambda m: f'args = "{m[1].strip()} {sys.argv[2]}"', s); assert n == 1
for e in tomllib.loads(s)['entry']:
    if e['type'] == 'xnu':
        assert len(e['args']) < 1024
        print('kernel arguments:', e['args'])
open(sys.argv[1], 'w').write(s)
PY
mcopy -o -i "$V" "$TOML" ::/EFI/UniXNU/unixnu.toml
MAGIC=$(python3 -Ic 'import subprocess, sys
p = subprocess.Popen(["mtype", "-i", sys.argv[1], "::/EFI/UniXNU/Payloads/kernel.macho"], stdout=subprocess.PIPE)
print(p.stdout.read(4).hex()); p.stdout.read(); sys.exit(p.wait())' "$V")
[ "$MAGIC" = cffaedfe ] || { echo "kernel.macho is not a 64-bit Mach-O file ($MAGIC)" >&2; exit 1; }
for f in kernel.macho kernel.macho.adt; do echo "$f sha256 $(mtype -i "$V" ::/EFI/UniXNU/Payloads/$f | sha256sum | cut -c1-16)"; done
ls -l "$OUT"; sha256sum "$OUT"
