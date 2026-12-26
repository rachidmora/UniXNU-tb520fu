#!/bin/bash
# Run on the tablet, in Linux. Makes /winpe/winpe.img from an official Windows 11 ARM64 ISO or ESD:
# a GPT disk image with one FAT32 partition holding the Windows boot files and boot.wim. Changes no partition.
# usage: sudo bash make-winpe-img.sh /path/to/windows.iso-or-esd
# DRV=/path/to/folder adds test-signed drivers (tb520pogo.inf + .sys) to this image: Windows PE then opens a command prompt
# instead of Setup, and test signing is switched on in the image's own boot settings. No installed Windows is changed.
set -euo pipefail
DRV=${DRV:-}
ISO=${1:?usage: sudo bash make-winpe-img.sh windows.iso-or-esd}
OUT=${OUT:-/winpe/winpe.img}
MAX=$((0x60000000))     # the UEFI's WinPE_Disk region
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
[ -f "$ISO" ] || { echo "no such file: $ISO" >&2; exit 1; }
for t in mkfs.fat mcopy mmd sfdisk; do command -v "$t" >/dev/null || { echo "missing $t: apt install mtools dosfstools fdisk" >&2; exit 1; }; done

mkdir -p "$(dirname "$OUT")"
M=$(mktemp -d "$(dirname "$OUT")/tmp.XXXXXX"); FAT=
trap 'if mountpoint -q "$M"; then umount "$M"; fi; rm -rf --one-file-system "$M" "$M.stage"; [ -z "$FAT" ] || rm -f "$FAT"' EXIT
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

if [ -n "$DRV" ]; then
  for t in wimlib-imagex; do command -v $t >/dev/null || { echo "missing $t: apt install wimtools" >&2; exit 1; }; done
  python3 -c 'import hivex' 2>/dev/null || { echo "missing python3-hivex: apt install python3-hivex" >&2; exit 1; }
  for f in tb520pogo.inf tb520pogo.sys tb520pogo.cat tb520vhfpe.inf tb520vhfpe.cat testcert.reg; do [ -f "$DRV/$f" ] || { echo "missing $DRV/$f" >&2; exit 1; }; done
  S="$M.stage"; rm -rf "$S"; mkdir -p "$S/tb520"
  cp "$WIM" "$S/boot.wim"; cp "$BCD" "$S/BCD"; chmod u+w "$S/boot.wim" "$S/BCD"
  cp "$DRV"/tb520pogo.{inf,sys,cat} "$DRV"/tb520vhfpe.{inf,cat} "$DRV/testcert.reg" "$S/tb520/"
  if [ -f "$DRV/tb520touch.sys" ]; then cp "$DRV"/tb520touch.{inf,sys,cat} "$S/tb520/"; echo "touchscreen driver: yes"; else echo "touchscreen driver: no"; fi
  printf '[LaunchApps]\r\n%%SYSTEMROOT%%\\System32\\cmd.exe, "/k X:\\tb520\\start.cmd"\r\n' > "$S/winpeshl.ini"
  printf '%s\r\n' '@echo off' 'mode con cols=150 lines=50 >nul 2>nul' 'wpeinit' 'reg import X:\tb520\testcert.reg' \
    'drvload X:\tb520\tb520vhfpe.inf' 'set R1=%errorlevel%' 'drvload X:\tb520\tb520pogo.inf' 'set R2=%errorlevel%' \
    'ping -n 4 127.0.0.1 >nul' 'drvload X:\tb520\tb520vhfpe.inf' 'set R3=%errorlevel%' \
    'set R4=none' 'if exist X:\tb520\tb520touch.inf drvload X:\tb520\tb520touch.inf' 'if exist X:\tb520\tb520touch.inf set R4=%errorlevel%' \
    'echo drvload results: %R1% %R2% %R3% touch %R4%' 'echo TOUCH TEST, 30 seconds: tap the TOP LEFT corner, then the BOTTOM RIGHT corner, then swipe.' 'set T0=%time%' 'ping -n 31 127.0.0.1 >nul' \
    'cls' 'echo === waited from %T0% to %time%' \
    'echo === SETUP ERRORS' \
    'for /f "usebackq tokens=1,*" %%a in ("X:\Windows\INF\setupapi.dev.log") do if "%%a"=="!!!" echo %%b' \
    'echo === DEVICES, drvload results: %R1% %R2% %R3% touch %R4%' \
    'pnputil /enum-devices /problem' 'pnputil /enum-devices /instanceid ACPI\TBTP0520\0' \
    'echo === TOUCH LOG' \
    'if exist X:\Windows\tb520touch.log (type X:\Windows\tb520touch.log) else (echo NO TOUCH LOG)' \
    'echo === END' \
    'echo Keyboard log: type X:\Windows\tb520pogo.log' 'echo X:\setup.exe starts Windows Setup.' > "$S/tb520/start.cmd"
  IDX=$(wimlib-imagex info "$S/boot.wim" | sed -n 's/^Boot Index: *//p')
  [ "${IDX:-0}" -ge 1 ] || { echo "boot.wim has no boot image" >&2; exit 1; }
  printf 'add "%s" /tb520\nadd "%s" /Windows/System32/winpeshl.ini\n' "$S/tb520" "$S/winpeshl.ini" | wimlib-imagex update "$S/boot.wim" "$IDX" >/dev/null
  python3 -I - "$S/BCD" <<'PY'
import struct, sys, hivex
h = hivex.Hivex(sys.argv[1], write=True)
n = 0
for obj in h.node_children(h.node_get_child(h.root(), 'Objects')):
    desc, el = h.node_get_child(obj, 'Description'), h.node_get_child(obj, 'Elements')
    if desc is None or el is None: continue
    if struct.unpack('<I', h.value_value(h.node_get_value(desc, 'Type'))[1][:4])[0] != 0x10200003: continue   # OS loader
    e = h.node_get_child(el, '16000049') or h.node_add_child(el, '16000049')                                    # testsigning
    h.node_set_value(e, {'key': 'Element', 't': 3, 'value': b'\x01'}); n += 1
assert n, 'no Windows loader entry in BCD'
h.commit(None); print('test signing on for', n, 'boot entry in the image')
PY
  WIM="$S/boot.wim"; BCD="$S/BCD"
fi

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
