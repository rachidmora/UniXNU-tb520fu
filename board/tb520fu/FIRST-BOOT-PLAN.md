# TB520FU macOS first-boot plan (2026-12-23)

Reference: the TB710FU port in this tree is hardware-verified on the same SoC (SM8650) up to a macOS desktop
(see STATUS.md). TB520FU is NOT verified on anything below the UEFI menu. Stage honesty (AGENTS.md section 3):
native compile != prelink != hardware boot != macOS userspace.

## Decision (2026-12-23)
Stock Qualcomm storage chain in UEFI is a dead end: HWIODxe asserts at DALModEnv.c line 115 even with
Env/Smem/DALSYS before it (dependency order verified from the stock depex). Sheng and TB710FU do not need it:
the macOS KERNEL reads UFS itself (ShengUfs / Tb710fuSourceStorage), UEFI only loads the payload from the boot image.
UEFI storage is therefore off the critical path.

## Milestone 1: XNU verbose text on screen, via `fastboot boot` (writes nothing)
1. UEFI (done): menu, keys.
2. Kernel + ADT + DarwinBoot payload embedded in the boot image (needs a macOS runner: GitHub Actions in this fork).
3. Test from the phone (Termux, root, OTG): `fastboot boot <image>`.

## What differs from TB710FU (all must be handled before Milestone 1 is believable)
| Item | TB710FU | TB520FU | Source |
| --- | --- | --- | --- |
| Panel | 3200x2000, NT36532 dual-DSI | 2944x1840, Tianma NT36532 dual-DSI DSC | DISPLAY.md |
| Framebuffer | stock splash | 0xd5100000, 0x2b00000 | MEASURED-STOCK.md |
| RAM window | 5 GiB used at 0x8C0000000 | 13 GiB at 0x8c0000000..0xbffffffff | MEASURED-STOCK.md |
| CPU | 6 cores enabled | 8 cores: 2xA520, 5xA720, 1xX4; cpu@0..700 | measured 2026-12-23 |
| Backlight | 2x SY7758 | 2x KTZ8866 | HARDWARE-VALUES.md |
| Audio | 4x AW88461 | 6x AW88461 | HARDWARE-VALUES.md |
| userdata | 214.7 GiB | 105.5 GiB (LBA 5972392..33621759), then 104 GiB linux | sgdisk 2026-12-23 |
| Storage layout | windows in 215 GiB userdata | NO free space; decision on where macOS lives is OPEN | needs owner OK |

## Not allowed without the owner's explicit OK
Any write to a partition (flash), including boot_b, vendor_boot, userdata or the linux partition.

## Update 2026-12-23: display code is NOT needed for Milestone 1
package/GopDisplayStart.cpp (3200x2000 EDID/timings) only runs when the kernel is booted with tb710fu-gop=1.
Milestone 1 (verbose text) leaves that argument off and uses the framebuffer UEFI hands over
(2944x1840, stride 11776, base 0xd5100000). The 2944x1840 timing/EDID rewrite moves to Milestone 2 (desktop).
