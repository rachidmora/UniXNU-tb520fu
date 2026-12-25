#!/bin/bash
# Run on the tablet, in Linux. Makes /winpe/winpe.img from an official Windows 11 ARM64 ISO:
# a GPT disk image with one FAT32 partition holding the Windows boot files and boot.wim. Changes no partition.
# usage: sudo bash make-winpe-img.sh /path/to/Win11_Arm64.iso
set -euo pipefail
ISO=${1:?usage: sudo bash make-winpe-img.sh Win11_Arm64.iso}
OUT=${OUT:-/winpe/winpe.img}
MAX=$((0x60000000))     # the UEFI's WinPE_Disk region
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -f "$ISO" ] || { echo "no such file: $ISO" >&2; exit 1; }
for t in mkfs.fat mcopy mmd sfdisk; do command -v "$t" >/dev/null || { echo "missing $t: apt install mtools dosfstools fdisk" >&2; exit 1; }; done

M=$(mktemp -d); FAT=
trap 'mountpoint -q "$M" && umount "$M"; rmdir "$M"; [ -z "$FAT" ] || rm -f "$FAT"' EXIT
mount -o loop,ro "$ISO" "$M"
ci() { find "$M" -ipath "$M/$1" -print -quit; }
LOADER=$(ci efi/boot/bootaa64.efi); BCD=$(ci efi/microsoft/boot/bcd); SDI=$(ci boot/boot.sdi); WIM=$(ci sources/boot.wim); FONTS=$(ci efi/microsoft/boot/fonts)
for f in "$LOADER" "$BCD" "$SDI" "$WIM"; do [ -f "$f" ] || { echo "not a Windows ARM64 ISO (missing a boot file)" >&2; exit 1; }; done

NEED=$(( $(stat -c %s "$WIM") + $(stat -c %s "$SDI") + 48*1024*1024 ))
MIB=$(( NEED / 1048576 + 1 ))
[ $(( (MIB + 2) * 1048576 )) -le "$MAX" ] || { echo "boot.wim is too large for the 1.5 GiB window ($MIB MiB)" >&2; exit 1; }
mkdir -p "$(dirname "$OUT")"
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
