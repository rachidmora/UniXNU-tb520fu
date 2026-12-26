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

## State (2026-12-26)
- Windows 11 runs from internal storage; keyboard cover and touch drivers installed. UEFI locks LUN1-4 (PadUfsHandoffDxe).
- Built here, never run on the device: Wi-Fi (PadWifiDxe + `windows/drivers/wifi`), power/volume keys (same package).
  Build: `windows/drivers/wifi/build.sh`, `firmware/build-on-vps.sh windows-wifi`, then `uboot-uefi/build.sh` with UEFI_IMG/OUT.
  Keep the known good `uboot-windows.img`.

## To do, in this order (reference: deinthoedoka/TB710FU-WOA, commit 8fa14c3, MIT / AGPL-3.0 per driver)
1. Test Wi-Fi and keys with the owner; fix from the screen log, `wifi-result.txt`, `C:\Windows\tb710wcn.log`.
2. Brightness: `tb710bl` drives SY7758; this tablet has two KTZ8866 (see HARDWARE-VALUES.md). Needs new register code.
3. Bluetooth: `tb710bt`; needs hmtbtfw20.tlv / hmtnv20 from the tablet.
4. Battery, charging, USB host: `tb710batt`; needs the ADSP started in UEFI.
5. Graphics: `tb710gpu` (AGPL-3.0); its display code is for a 3200x2000 panel, this one is 2944x1840 (DISPLAY.md).
6. Sound (6x AW88461 instead of 4), CPU scaling (8 cores instead of 6), sensors, lid, camera.
Add one driver at a time, keep the last working start file.
