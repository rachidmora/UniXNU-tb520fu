# Handoff: Windows drivers for the TB520FU (for a Claude Code session on the tablet or on the build machine)

Read first: `FIRST-BOOT-PLAN.md` (results log), `HARDWARE-VALUES.md`, `windows/drivers/*/build.sh`, and the repository's AGENTS.md.

## Owner and way of working
- Answer in short, simple English. One step at a time, exact commands. Say what is tested and what is not.
- The build machine cannot reach the tablet. Builds that need `~/tb` (Mu tree, signing key) run on the build machine.
- On the tablet (Debian, this repository in `~/ufork`): you can read the hardware, files and logs yourself. Do not run as root; ask the owner
  before every `sudo` command. A wrong write to a disk can destroy Linux, Android or the boot partitions: show the command and wait for yes.
  For builds use `ssh` to the build machine (ask the owner for the address; never write it into the repository).

## Hard rules
- Never ask for or store passwords. The owner types them.
- Never write or flash a partition without the owner's clear yes. Test boots with `fastboot boot` only.
- Never flash TB710FU-WOA images (they would erase Android and replace the Linux U-Boot).
- The repositories are public: never commit firmware, Qualcomm/Dell/Lenovo files, built drivers containing them, boot images or keys.
- The signing key in `~/tb/win/testkey` stays on this machine.
- On this machine do not delete the website, the kernel folders, `~/tb/mu` or `~/tb/tb520fu-linux` (work that is not in Git).
- Record Origin and Origin-Commit for code taken from elsewhere.
- Windows partitions may only be changed from Linux while unmounted and after a clean Windows shutdown (`windows/add-files.py`).

## State (2026-12-27)
- Windows 11 runs from internal storage; keyboard cover and touch drivers installed. UEFI locks LUN1-4 (PadUfsHandoffDxe).
- Never run on the device: Wi-Fi (PadWifiDxe + `windows/drivers/wifi`), power/volume keys, Bluetooth, brightness
  (`INSTALL-BRIGHTNESS.cmd`), GPU first stage (`windows/drivers/gpu`, compiles on GitHub, no user-mode drivers).
- Not yet built on the build machine. Inputs: the Dell driver in `~/tb/win/wifi-dell/qcwlanhmt8380` and the tablet's
  firmware in `~/tb/win/fw` (the owner copies both from the tablet; check they are there).
- Build order: `windows/drivers/wifi/build.sh`, `firmware/build-on-vps.sh windows-wifi`, then `uboot-uefi/build.sh` with
  `UEFI_IMG=~/tb/win/uefi-windows-wifi.img OUT=~/tb/win/uboot-windows-wifi.img`. Keep the known good `uboot-windows.img`.
  The package is copied into Windows from Linux with `windows/add-files.py` (check-only without `--apply`).

## To do, in this order (reference: deinthoedoka/TB710FU-WOA, commit 8fa14c3, MIT / AGPL-3.0 per driver)
1. Build the above, fix build errors. Then test Wi-Fi and keys with the owner: screen log, `wifi-result.txt`, `C:\Windows\tb710wcn.log`.
2. Test Bluetooth, then brightness.
3. GPU: `windows/drivers/gpu/build.sh` only after Wi-Fi works; read its README (undo from Linux) first. Then the
   user-mode drivers (Mesa, source only: SharkyWoA/Adreno740-UMD-Mesa).
4. Battery, charging, USB host: `tb710batt`; needs the ADSP started in UEFI.
5. Sound (6x AW88461 instead of 4), CPU scaling (8 cores instead of 6), sensors, lid, camera.
Add one driver at a time, keep the last working start file.
