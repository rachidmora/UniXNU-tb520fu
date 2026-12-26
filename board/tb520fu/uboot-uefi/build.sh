#!/bin/bash
# U-Boot (starts UFS) + UEFI in one boot image, for `fastboot boot` only. Nothing is flashed.
# Works in a copy, so the daily Linux U-Boot tree is not changed.
# usage: bash build.sh        env: LINUX_REPO, UEFI_IMG, OUT, WORK, GKI
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
LINUX_REPO=${LINUX_REPO:-$HOME/tb/tb520fu-linux}
SRC=${SRC:-$LINUX_REPO/u-boot}
PORT="$LINUX_REPO/uboot"
UEFI_IMG=${UEFI_IMG:-$HOME/tb/win/uefi-storage.img}
OUT=${OUT:-$HOME/tb/win/uboot-uefi.img}
WORK=${WORK:-$HOME/tb/win/u-boot-uefi}
GKI=${GKI:-$HOME/tb520fu-gki-r13}
UEFI_OFFSET=$((0x800000))
for f in "$SRC/Makefile" "$PORT/androidboot.c" "$UEFI_IMG" "$GKI/tools/mkbootimg/mkbootimg.py"; do
  [ -f "$f" ] || { echo "missing input: $f" >&2; exit 1; }
done
export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
command -v "${CROSS_COMPILE}gcc" >/dev/null || { echo "missing ${CROSS_COMPILE}gcc" >&2; exit 1; }

if [ ! -f "$WORK/.tb520fu-ready" ]; then
  rm -rf "$WORK"; mkdir -p "$WORK"
  tar -C "$SRC" --exclude=./.git --exclude=./.output -cf - . | tar -C "$WORK" -xf -
  grep -q TB520FU_BOOTFLAG "$WORK/arch/arm/mach-snapdragon/Kconfig" || \
    patch -d "$WORK" --batch --forward -p1 -i "$PORT/0001-tb520fu-upstream-changes.patch"
  patch -d "$WORK" --batch --forward -p1 -i "$HERE/ufs-clock.patch"
  touch "$WORK/.tb520fu-ready"
fi
cp "$PORT/androidboot.c" "$PORT/bootflag.c" "$WORK/arch/arm/mach-snapdragon/"
cp "$PORT/sm8650-lenovo-tb520fu.dts" "$HERE/sm8650-lenovo-tb520fu-uefi.dts" "$WORK/dts/upstream/src/arm64/qcom/"
cp "$HERE/sm8650-lenovo-tb520fu-uefi-u-boot.dtsi" "$WORK/arch/arm/dts/"
cp "$HERE/tb520fu-uefi.config" "$HERE/tb520fu-uefi.env" "$WORK/board/qualcomm/"
make -C "$WORK" O=.output qcom_defconfig tb520fu-uefi.config </dev/null >/dev/null
for want in CONFIG_UFS_QCOM CONFIG_SCSI CONFIG_FS_BTRFS CONFIG_CMD_FS_GENERIC CONFIG_CLK_QCOM_SM8650 CONFIG_PHY_QCOM_QMP_UFS CONFIG_ENV_IS_NOWHERE CONFIG_VIDEO_SIMPLE CONFIG_DM_REGULATOR_QCOM_RPMH CONFIG_CMD_REGULATOR; do
  grep -q "^$want=y" "$WORK/.output/.config" || { echo "ERROR: $want is not enabled" >&2; exit 1; }
done
make -C "$WORK" O=.output -j"$(nproc)" </dev/null

python3 -I - "$WORK/.output/u-boot.bin" "$UEFI_IMG" "$WORK/combined.Image" "$UEFI_OFFSET" <<'PY'
import struct, sys, zlib
uboot, uefi_img, out, offset = open(sys.argv[1], 'rb').read(), open(sys.argv[2], 'rb').read(), sys.argv[3], int(sys.argv[4])
assert uboot[56:60] == b'ARM\x64', 'u-boot.bin has no arm64 header'
assert len(uboot) + 0x400000 <= offset, 'u-boot.bin is too large'
assert uefi_img[:8] == b'ANDROID!', 'UEFI input is not a boot image'
ksize, = struct.unpack_from('<I', uefi_img, 8)
kernel = uefi_img[4096:4096 + ksize]
if kernel[:2] == b'\x1f\x8b':
    d = zlib.decompressobj(31)
    kernel = d.decompress(kernel)
    assert d.eof, 'truncated UEFI gzip'
assert kernel[56:60] == b'ARM\x64', 'UEFI has no arm64 header'
data = bytearray(uboot.ljust(offset, b'\0') + kernel)
struct.pack_into('<QQQ', data, 8, 0, len(data), 0xa)
open(out, 'wb').write(data)
print('u-boot', len(uboot), 'uefi', len(kernel), 'combined', len(data))
PY
python3 "$GKI/tools/mkbootimg/mkbootimg.py" --header_version 4 --os_version 16.0.0 --os_patch_level 2026-08 \
  --kernel "$WORK/combined.Image" --output "$OUT"
ls -l "$OUT"; sha256sum "$OUT"
echo "Test (does not flash): fastboot boot $(basename "$OUT")"
