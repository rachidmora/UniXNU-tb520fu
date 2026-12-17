# TB520FU UEFI package (draft copy of UniXNU-caihong firmware/)

Status: **copied and partly edited. Never built. Never run on hardware.**

Source: breezeczz/UniXNU-caihong, firmware/ (OnePlus Pad, OPD2404, SM8650).

## Changed
- Package renamed caihongPkg -> tb520fuPkg, platform dir OnePlus -> Lenovo, `Binaries/caihong/` -> `Binaries/tb520fu/`
- SMBIOS strings and device model: Lenovo TB520FU
- Frame buffer 3000x2120 -> 2944x1840 in tb520fu.dsc and in PadProbeResetDxe.c
  (framebuffer base 0xd5100000 and size 0x2b00000 are already identical on both tablets)

## NOT changed yet (known gaps)
- `Include/RAW.inc` still names the caihong panel config `Panel_csot_nt36532_2120_3000_dual_dsc_144hz_vid.xml`; the TB520FU
  (Tianma NT36532) needs its own panel file from the stock `uefi_a` image
- MemoryMapLib.c is caihong's table, unchanged. TB520FU additionally has free RAM 0xe1bb0000..0xf37fffff, left reserved on purpose
- Debug strings still say OPD2404; scope name `tb520fu` may not exist in the Silicium/Mu repos (scopes are matched by name)
- patches/*opd2404* apply to DarwinBoot/Mu and have not been re-checked against the TB520FU
- Panel register checks in PadProbeResetDxe.c are caihong's and unverified for the Tianma panel
- Stock EFI payloads (Binaries/tb520fu/...) must be extracted from the private `uefi_a` dump; they must not be committed
