#!/usr/bin/env bash
# TB520FU UEFI preparation and build on a Linux host. DRAFT: never run to completion.
# Mirrors UniXNU-caihong scripts/prepare_pad_firmware.py. Stock firmware stays private in $OUT; nothing is flashed.
# Usage: build-on-vps.sh prepare   (steps 1-6)    |    build-on-vps.sh build   (step 7)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
MU=${MU:-$HOME/tb/mu}                 # Mu-Silicium at fb4efb37 with submodules
UNIXNU=${UNIXNU:-$HOME/tb/UniXNU}     # UniXNU 429d337 + DarwinBoot submodule
SECTIONS=${SECTIONS:-$HOME/tb/sections}   # PadFirmware output
OUT=${OUT:-$HOME/tb/tb520fu-private}  # private extracted binaries, never committed
IMG_SHA=${IMG_SHA:-bf4ac490bacf895827c37369fbf0cd08d30ff5b2f52d50ee5da8059a8502a1a3}
step() { printf '\n== %s\n' "$*"; }

prepare() {
  step "1 UniXNU source"
  if [ ! -d "$UNIXNU/.git" ]; then
    mkdir -p "$UNIXNU" && git -C "$UNIXNU" init -q
    git -C "$UNIXNU" fetch -q --depth 1 https://github.com/UniXNU/UniXNU 429d337ca53c8f88759710c4daf35bd6ff502f5f
    git -C "$UNIXNU" checkout -q FETCH_HEAD
  fi
  git -C "$UNIXNU" submodule update --init --depth 1 drivers/DarwinBoot
  test -d "$UNIXNU/drivers/DarwinBoot/DarwinBootPkg" || { echo "DarwinBootPkg missing"; exit 1; }

  step "2 platform and resources into the Mu tree"
  cp -r "$HERE/Platforms" "$HERE/Resources" "$MU/"

  step "3 DarwinBoot loader and its patches"
  LOADER="$MU/BoardDarwinBoot"
  if [ ! -f "$LOADER/.patched" ]; then
    mkdir -p "$LOADER" && cp -r "$UNIXNU/drivers/DarwinBoot/DarwinBootPkg" "$LOADER/"
    for p in darwinboot-dxe-console darwinboot-opd2404-window darwinboot-opd2404-log darwinboot-opd2404-handoff \
             darwinboot-opd2404-watchdog darwinboot-opd2404-ram-aperture darwinboot-opd2404-display-watchdog; do
      echo "patch $p"; (cd "$LOADER" && patch --batch --forward -p1 -i "$HERE/patches/$p.patch")
    done
    touch "$LOADER/.patched"
  fi
  cp "$HERE/Platforms/Lenovo/tb520fuPkg/Include/PadHandoffWatchdog.h" "$LOADER/DarwinBootPkg/Driver/PadHandoffWatchdog.h"

  step "4 Mu-Silicium entry and boot shim patches"
  SEC="$MU/Silicon/Silicium/SiliciumPkg/Sec/Sec.c"
  if ! grep -q gSecEntryArg0 "$SEC"; then
    for f in Sec/AArch64/ModuleEntryPoint.S Sec/Sec.c Sec/Sec.inf SiliciumPkg.dec; do sed -i 's/\r$//' "$MU/Silicon/Silicium/SiliciumPkg/$f"; done
    git -C "$MU" apply "$HERE/patches/mu-entry-fdt.patch"
  fi
  grep -q 'FD_SIZE + (_Payload - _Head)' "$MU/BootShim/BootShim.S" || git -C "$MU" apply "$HERE/patches/bootshim-image-size.patch"

  step "4b ramoops console mirror (firmware log readable from Linux after reset)"
  python3 -I "$HERE/patches/serial-ramoops-mirror.py" "$MU/Silicon/Silicium/SiliciumPkg/Library/FrameBufferSerialPortLib/FrameBufferSerialPortLib.c"

  step "5 stock firmware into Binaries/tb520fu (private)"
  mkdir -p "$OUT"
  python3 -I "$HERE/import_firmware.py" --uefi "$MU" --sections "$SECTIONS" --out "$OUT" --image-sha256 "$IMG_SHA"

  step "6 workspace link for UniXNU packages"
  [ -e "$MU/UniXNU" ] || ln -s "$UNIXNU" "$MU/UniXNU"
  echo "prepared. next: $0 build"
}

dtb() {
  step "DTB from stock vendor_boot + dtbo"
  command -v fdtoverlay >/dev/null || { echo "install device-tree-compiler (fdtoverlay)"; exit 1; }
  T=${DTBSRC:-$HOME/tb}
  for f in vendor_boot dtbo; do [ -f "$T/$f.img" ] || gunzip -kf "$T/$f.img.gz"; done
  python3 -I "$HERE/compose_dtb.py" --vendor-boot "$T/vendor_boot.img" --dtbo "$T/dtbo.img" \
    --dtb-idx "${DTB_IDX:-6}" --dtbo-idx "${DTBO_IDX:-37}" --out "$MU/Resources/DTBs/tb520fu.dtb"
}

build() {
  step "7 build"
  cd "$MU"
  [ -d .venv ] || python3 -m venv .venv
  . .venv/bin/activate
  pip install -q -r pip-requirements.txt
  python3 build_uefi.py -d tb520fu -r DEBUG 2>&1 | tail -60
}

# Diagnostic image: firmware shows up on the PC as USB 1209:0001, sends its log, then resets the tablet.
usblog() {
  step "USB-log diagnostic build"
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"   # always back up the fresh copy (a stale backup once hid new switches)
  sed -i -e 's/DEFINE PAD_PROBE_RESET *= 0/DEFINE PAD_PROBE_RESET         = 1/' \
         -e 's/DEFINE PAD_PROBE_EXCEPTION_RESET *= 0/DEFINE PAD_PROBE_EXCEPTION_RESET = 1/' \
         -e 's|DEFINE PAD_PROBE_OUTPUT *= .*|DEFINE PAD_PROBE_OUTPUT        = Build/tb520fuPkg|' \
         -e 's/DEFINE PAD_PROBE_USB_LOG *= 0/DEFINE PAD_PROBE_USB_LOG       = 1/' "$D"
  build
  cp "$D.orig" "$D"
  ls -l "$MU"/Mu-tb520fu-*.img
}

# Diagnostic image: stock Qualcomm DisplayDxe + our Tianma panel file lights the screen itself, no auto reset.
native() {
  step "native-display diagnostic build"
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"   # always back up the fresh copy (a stale backup once hid new switches)
  cp "$D.orig" "$D"
  sed -i 's/DEFINE PAD_NATIVE_DISPLAY *= 0/DEFINE PAD_NATIVE_DISPLAY      = 1/' "$D"
  build
  cp "$D.orig" "$D"
  ls -l "$MU"/Mu-tb520fu-*.img
}

# Diagnostic image: votes the display power rails before ClockDxe can cut them (as the OnePlus Pad firmware does).
# A 32 s hardware watchdog resets the tablet afterwards, so the screen can be read for about 30 s.
rail() {
  step "display-rail-vote diagnostic build"
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"   # always back up the fresh copy (a stale backup once hid new switches)
  cp "$D.orig" "$D"
  sed -i -e 's/DEFINE PAD_PROBE_RESET *= 0/DEFINE PAD_PROBE_RESET         = 1/' \
         -e 's/DEFINE PAD_PROBE_HARDWARE_WATCHDOG *= 0/DEFINE PAD_PROBE_HARDWARE_WATCHDOG = 1/' \
         -e 's/DEFINE PAD_SPLASH_RAIL_VOTE *= 0/DEFINE PAD_SPLASH_RAIL_VOTE    = 1/' \
         -e 's|DEFINE PAD_PROBE_OUTPUT *= .*|DEFINE PAD_PROBE_OUTPUT        = Build/tb520fuPkg|' "$D"
  build
  cp "$D.orig" "$D"
  ls -l "$MU"/Mu-tb520fu-*.img
}

# Diagnostic image: plain firmware plus an on-screen heartbeat bar and stage squares (blue=loaded, red=EndOfDxe, green=BDS).
marks() {
  step "stage-marks diagnostic build"
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"   # always back up the fresh copy (a stale backup once hid new switches)
  cp "$D.orig" "$D"
  sed -i 's/DEFINE PAD_STAGE_MARKS *= 0/DEFINE PAD_STAGE_MARKS         = 1/' "$D"
  build
  cp "$D.orig" "$D"
  ls -l "$MU"/Mu-tb520fu-*.img
}

# Minimal image (the TB710FU approach): open-source drivers only, no stock Qualcomm DXE, the bootloader's screen is kept.
# Includes the on-screen stage marks (MARKS=0 to drop), the PMIC key driver (KEYS=0) and the UFS chain level (UFS=0..16, default 0 = off).
ramdisk() {
  step "minimal open-source-only build (PAD_RAMDISK_ONLY)"
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"   # always back up the fresh copy (a stale backup once hid new switches)
  cp "$D.orig" "$D"
  sed -i -e 's/DEFINE PAD_RAMDISK_ONLY *= 0/DEFINE PAD_RAMDISK_ONLY        = 1/' \
         -e "s/DEFINE PAD_STAGE_MARKS *= 0/DEFINE PAD_STAGE_MARKS         = ${MARKS:-1}/" \
         -e "s/DEFINE PAD_KEYS *= 0/DEFINE PAD_KEYS                = ${KEYS:-1}/" \
         -e "s/DEFINE PAD_PROTO_PROBE *= 0/DEFINE PAD_PROTO_PROBE         = ${PROBE:-0}/" \
         -e "s/DEFINE PAD_UFS_CHAIN *= 0/DEFINE PAD_UFS_CHAIN           = ${UFS:-0}/" "$D"
  build
  cp "$D.orig" "$D"
  ls -l "$MU"/Mu-tb520fu-*.img
}

# UFS-capable image, first step towards Windows: stock storage drivers in the order TB710FU-WOA uses on the same SoC.
# Restores the Mu tree afterwards, so the other build modes stay unchanged.
storage() {
  IMAGE=${IMAGE:-uefi-storage}
  step "UFS storage build (PAD_STORAGE, TB710FU-WOA driver order): $IMAGE"
  prepare
  D="$MU/Platforms/Lenovo/tb520fuPkg/tb520fu.dsc"
  cp "$D" "$D.orig"
  sed -i -e 's/DEFINE PAD_RAMDISK_ONLY *= 0/DEFINE PAD_RAMDISK_ONLY        = 1/' \
         -e 's/DEFINE PAD_STORAGE *= 0/DEFINE PAD_STORAGE             = 1/' \
         -e "s/DEFINE PAD_ACPI *= 0/DEFINE PAD_ACPI                = ${ACPI:-1}/" \
         -e "s/DEFINE PAD_WINDOWS_UFS *= 0/DEFINE PAD_WINDOWS_UFS         = ${WINDOWS_UFS:-0}/" \
         -e "s/DEFINE PAD_WINDOWS_WIFI *= 0/DEFINE PAD_WINDOWS_WIFI        = ${WINDOWS_WIFI:-0}/" \
         -e "s/DEFINE PAD_WINDOWS_ADSP *= 0/DEFINE PAD_WINDOWS_ADSP        = ${WINDOWS_ADSP:-0}/" \
         -e "s/DEFINE PAD_WINDOWS_USB *= 0/DEFINE PAD_WINDOWS_USB         = ${WINDOWS_USB:-0}/" \
         -e "s/DEFINE PAD_KEYS *= 0/DEFINE PAD_KEYS                = ${KEYS:-1}/" "$D"
  if [ "${WINDOWS_UFS:-0}" = 1 ]; then
    # only in the Mu tree; prepare() copies the table without storage back before every other build
    cp "$HERE/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT-storage.aml" "$MU/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT.aml"
  fi
  if [ "${WINDOWS_USB:-0}" = 1 ]; then
    cp "$HERE/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT-usb.aml" "$MU/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT.aml"
  fi
  if [ "${WINDOWS_IDLE:-0}" = 1 ]; then
    cp "$HERE/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT-idle.aml" "$MU/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT.aml"
  fi
  if [ "${WINDOWS_ADSP:-0}" = 1 ]; then
    python3 -I "$HERE/patches/uefipil-adsp-by-name.py" "$MU/Binaries/tb520fu/RawFiles/uefipil.cfg" "${ADSP_PARTITION:-modem_b}"
  fi
  STORAGE_PATCHES="mu-smmu-ufs-only mu-simplefb-display-clocks mu-lanai-actlr"
  for p in $STORAGE_PATCHES; do git -C "$MU" apply --check "$HERE/patches/$p.patch"; done
  storage_restore() {
    for p in $STORAGE_PATCHES; do git -C "$MU" apply -R "$HERE/patches/$p.patch" 2>/dev/null || true; done
    cp "$D.orig" "$D"
    cp "$HERE/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT.aml" "$MU/Platforms/Lenovo/tb520fuPkg/AcpiTables/DSDT.aml"
  }
  trap storage_restore EXIT
  for p in $STORAGE_PATCHES; do git -C "$MU" apply "$HERE/patches/$p.patch"; done
  rm -f "$MU"/Mu-tb520fu-*.img
  build
  mkdir -p "$HOME/tb/win"
  cp "$MU"/Mu-tb520fu-0.img "$HOME/tb/win/$IMAGE.img"
  ls -l "$HOME/tb/win/$IMAGE.img"; sha256sum "$HOME/tb/win/$IMAGE.img"
}

# The same, but Windows gets the internal storage (UFS0 in the DSDT). Only for Windows installed by windows/install-windows.py.
windows() { WINDOWS_UFS=1; ACPI=1; IMAGE=uefi-windows; storage; }
# The same plus the Wi-Fi chip (PadWifiDxe). A separate file, so that uefi-windows.img stays as the known good one.
windows_wifi() { WINDOWS_UFS=1; WINDOWS_WIFI=1; ACPI=1; IMAGE=uefi-windows-wifi; storage; }
# Wi-Fi image plus the ADSP start before Windows (battery, charging, USB power). Separate file: test with fastboot boot.
windows_adsp() { WINDOWS_UFS=1; WINDOWS_WIFI=1; WINDOWS_ADSP=1; ACPI=1; IMAGE=uefi-windows-adsp; storage; }
# The ADSP image plus USB host for Windows. New and untested: separate file, test with fastboot boot.
windows_usb() { WINDOWS_USB=1; WINDOWS_UFS=1; WINDOWS_WIFI=1; WINDOWS_ADSP=1; ACPI=1; IMAGE=uefi-windows-usb; storage; }
# The USB image plus CPU idle states (_LPI). New and untested: separate file, test with fastboot boot.
windows_idle() { WINDOWS_IDLE=1; WINDOWS_USB=1; WINDOWS_UFS=1; WINDOWS_WIFI=1; WINDOWS_ADSP=1; ACPI=1; IMAGE=uefi-windows-idle; storage; }

case "${1:-}" in prepare) prepare ;; dtb) dtb ;; build) build ;; usblog) usblog ;; native) native ;; rail) rail ;; marks) marks ;; ramdisk) ramdisk ;; storage) storage ;; windows) windows ;; windows-wifi) windows_wifi ;; windows-adsp) windows_adsp ;; windows-usb) windows_usb ;; windows-idle) windows_idle ;; *) echo "usage: $0 prepare|dtb|build|usblog|native|rail|marks|ramdisk|storage|windows|windows-wifi|windows-adsp|windows-usb|windows-idle"; exit 2 ;; esac
