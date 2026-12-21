# TB520FU UEFI package (draft copy of UniXNU-caihong firmware/)

Status: **copied and partly edited. Never built. Never run on hardware.**

Source: breezeczz/UniXNU-caihong, firmware/ (OnePlus Pad, OPD2404, SM8650).

## Changed
- Package renamed caihongPkg -> tb520fuPkg, platform dir OnePlus -> Lenovo, `Binaries/caihong/` -> `Binaries/tb520fu/`
- SMBIOS strings and device model: Lenovo TB520FU
- Frame buffer 3000x2120 -> 2944x1840 in tb520fu.dsc and in PadProbeResetDxe.c
  (framebuffer base 0xd5100000 and size 0x2b00000 are already identical on both tablets)

## NOT changed yet (known gaps)
- MemoryMapLib.c is caihong's table, unchanged. TB520FU additionally has free RAM 0xe1bb0000..0xf37fffff, left reserved on purpose
- Debug strings still say OPD2404; scope name `tb520fu` may not exist in the Silicium/Mu repos (scopes are matched by name)
- patches/*opd2404* apply to DarwinBoot/Mu and have not been re-checked against the TB520FU
- Panel register checks in PadProbeResetDxe.c are caihong's and unverified for the Tianma panel
- Stock EFI payloads (Binaries/tb520fu/...) must be extracted from the private `uefi_a` dump; they must not be committed

## Verified against the real TB520FU uefi_a (2026-12-17, sha256 bf4ac490...a1a3)
- Extracted with WOA-Project/UEFIReader through caihong's PadFirmware adapter (156 firmware records)
- check_sections.py: 106 required stock pieces, 0 missing, 0 file-GUID mismatches
- Panel: Panel_lapis_tianma_nt36532_dsc_3k_video.xml (GUID 7bc23d2d-5d4b-4330-8153-c25402812a7a); 16 foreign panel entries and OplusProject removed
- uefiplat.cfg holds general settings only (IMEM 0x14680000, 8 CPUs). The memory map is not in this image, so MemoryMapLib.c
  stays caihong's table, cross-checked against the stock FDT reserved-memory list (see MEASURED-STOCK.md)
- Still never built, never run on hardware

## Milestone: first working UEFI (2026-12-21)

`build-on-vps.sh ramdisk` (PAD_RAMDISK_ONLY=1, open-source EDK2 drivers only, no stock Qualcomm DXE,
bootloader-lit screen kept) booted with `fastboot boot` on the TB520FU: banner, then the UniXNU boot menu.
Image sha256 9345c9d9524f52581812245b91e40ed001ba890f9b2182e4f42b17905a80cbb5, nothing written to any partition.

Root cause of the earlier black screen / hang: the first image loaded ~100 stock Qualcomm DXE drivers (copied from the
OnePlus Pad recipe). The TB710FU port documents the same failure on a Lenovo SM8650 tablet ("all-vendor boot went black")
and uses open-source drivers only. Lesson: follow the same-vendor, same-SoC reference first.

Not yet verified: touch/keys in the menu, UFS access, payload (macOS) boot, USB in firmware.
