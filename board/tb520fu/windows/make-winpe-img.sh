#!/bin/bash
# Run on the tablet, in Linux. Makes /winpe/winpe.img from an official Windows 11 ARM64 ISO or ESD:
# a GPT disk image with one FAT32 partition holding the Windows boot files and boot.wim. Changes no partition.
# usage: sudo bash make-winpe-img.sh /path/to/windows.iso-or-esd
set -euo pipefail
ISO=${1:?usage: sudo bash make-winpe-img.sh windows.iso-or-esd}
OUT=${OUT:-/winpe/winpe.img}
MAX=$((0x60000000))     # the UEFI's WinPE_Disk region
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -f "$ISO" ] || { echo "no such file: $ISO" >&2; exit 1; }
for t in mkfs.fat mcopy mmd sfdisk; do command -v "$t" >/dev/null || { echo "missing $t: apt install mtools dosfstools fdisk" >&2; exit 1; }; done

mkdir -p "$(dirname "$OUT")"
M=$(mktemp -d "$(dirname "$OUT")/tmp.XXXXXX"); FAT=
trap 'if mountpoint -q "$M"; then umount "$M"; fi; rm -rf --one-file-system "$M"; [ -z "$FAT" ] || rm -f "$FAT"' EXIT
if [ "$(head -c 5 "$ISO")" = MSWIM ]; then
  # Microsoft ESD: image 1 = setup media files, 2 = Windows PE, 3 = Windows Setup. boot.wim is rebuilt from 2 and 3.
  command -v wimlib-imagex >/dev/null || { echo "missing wimlib-imagex: apt install wimtools" >&2; exit 1; }
  wimlib-imagex info "$ISO" 1 | grep -q "Windows Setup Media" || { echo "image 1 is not Windows Setup Media" >&2; exit 1; }
  for i in 2 3; do
    wimlib-imagex info "$ISO" $i | grep -qE "Architecture: *ARM64" || { echo "image $i is not ARM64" >&2; exit 1; }
  done
  wimlib-imagex apply "$ISO" 1 "$M" --no-acls
  WIMOUT=$(find "$M" -maxdepth 1 -iname sources -print -quit); [ -n "$WIMOUT" ] || { WIMOUT="$M/sources"; mkdir "$WIMOUT"; }
  rm -f "$WIMOUT/boot.wim"
  wimlib-imagex export "$ISO" 2 "$WIMOUT/boot.wim" --compress=LZX
  wimlib-imagex export "$ISO" 3 "$WIMOUT/boot.wim" --boot
else
  mount -o loop,ro "$ISO" "$M"
fi
ci() { find "$M" -ipath "$M/$1" -print -quit; }
LOADER=$(ci efi/boot/bootaa64.efi); BCD=$(ci efi/microsoft/boot/bcd); SDI=$(ci boot/boot.sdi); WIM=$(ci sources/boot.wim); FONTS=$(ci efi/microsoft/boot/fonts)
for f in "$LOADER" "$BCD" "$SDI" "$WIM"; do [ -f "$f" ] || { echo "not Windows ARM64 setup media (missing a boot file)" >&2; exit 1; }; done

NEED=$(( $(stat -c %s "$WIM") + $(stat -c %s "$SDI") + 48*1024*1024 ))
MIB=$(( NEED / 1048576 + 1 ))
[ $(( (MIB + 2) * 1048576 )) -le "$MAX" ] || { echo "boot.wim is too large for the 1.5 GiB window ($MIB MiB)" >&2; exit 1; }
FAT="$OUT.fat"
rm -f "$FAT" "$OUT"
truncate -s "${MIB}M" "$FAT"
mkfs.fat -F 32 -S 512 -h 2048 -n WINPE "$FAT" >/dev/null
mmd -i "$FAT" ::/EFI ::/EFI/BOOT ::/EFI/Microsoft ::/EFI/Microsoft/Boot ::/EFI/Microsoft/Boot/Fonts ::/boot ::/sources
mcopy -i "$FAT" "$LOADER" ::/EFI/BOOT/BOOTAA64.EFI
mcopy -i "$FAT" "$BCD" ::/EFI/Microsoft/Boot/BCD
mcopy -i "$FAT" "$SDI" ::/boot/boot.sdi
[ -z "$FONTS" ] || for f in "$FONTS"/*; do mcopy -i "$FAT" "$f" ::/EFI/Microsoft/Boot/Fonts/; done
echo "copying boot.wim ($(( $(stat -c %s "$WIM") / 1048576 )) MiB)"
mcopy -i "$FAT" "$WIM" ::/sources/boot.wim

truncate -s "$((MIB + 2))M" "$OUT"
printf 'label: gpt\nstart=2048, size=%d, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name=WINPE\n' $((MIB * 2048)) | sfdisk -q "$OUT"
dd if="$FAT" of="$OUT" bs=1M seek=1 conv=notrunc status=none
cmp -n $((MIB * 1048576)) "$FAT" "$OUT" 0 1048576
sync
ls -l "$OUT"; sha256sum "$OUT"
