# What TB520FU can reuse from UniXNU-caihong (OnePlus Pad, OPD2404)

Documentation only. Nothing here is built, booted or verified on a TB520FU.
Source: breezeczz/UniXNU-caihong (board.toml, porting.toml, dts/opd2404.dts), read 2026-12-16.

| Item | caihong (OPD2404) | TB520FU (this repo) | Reuse |
|---|---|---|---|
| SoC | SM8650 | SM8650 | yes, same SoC patches |
| Board profile style | `board.toml` + `porting.toml`, soc_source sm8550 dtsi | none yet | copy the structure |
| RAM | 16 GiB, 14.33 GiB usable; free RAM 0x8c0000000 (5 GiB) + 0xa00000000 (8 GiB) | ~14 GiB; 0x8c0000000..0xbffffffff (13 GiB, same range) | nearly identical, see CORRECTION below |
| UEFI | Mu-Silicium caihongPkg, FD 4 MiB at 0xa7100000 | none | needs a new platform package |
| Boot | DarwinBoot, direct UFS, Android v4 carrier image | U-Boot in boot_b today | UEFI path, not U-Boot |
| Storage | UFS 4.0, APFS partition | UFS (same family) | likely reusable driver |
| Backlight | dual KTZ8866 | dual KTZ8866 (0x11, GPIO 82) | driver likely reusable, addresses differ |
| Audio amps | six AW88261 | six AW88461 | different chip variant, check driver |
| Wi-Fi/BT | WCN7850 | WCN7850 | yes |
| Display | dual DSI 3000x2120 | bonded dual-DSI DSC video 2944x1840 120 Hz (Tianma or BOE NT36532) | new panel config |
| Touch/pen | working | NT36523/32 SPI | new driver config |
| GPU | Adreno 750, NativeMetal | Adreno 750 | yes |

Next real steps (unchanged): serial console first, capture stock FDT and memory map, then a new UEFI platform package.

## CORRECTION (2026-12-17)
Earlier text said the RAM windows differ. After reading firmware/Platforms/OnePlus/caihongPkg/Library/MemoryMapLib/MemoryMapLib.c
the two tablets turn out to have almost the same physical map. caihong lists 0x8c0000000+0x140000000 and 0xa00000000+0x200000000
as free RAM, which together are the same 13 GiB range measured on the TB520FU. Its reserved regions (0xd4e23000, 0xf3800000,
0xf7c00000, 0xff800000, 0x86b00000, 0x82800000 ...) also match the TB520FU stock reserved-memory list. The display reserve is
0xd5100000 size 0x2b00000 on both. Recheck (script comparison against the 22 stock reserved regions): 15 match caihong exactly, 7 are covered by coarser caihong regions
(HYP, XBL/AOP, PIL). None are missing. The earlier "qdss is freed on TB520FU" remark was wrong: the stock tree reserves it at
0x82800000 size 0x2000000 exactly like caihong; Android's /proc/iomem only labels it System RAM. The only real difference seen is free RAM at
0xe1bb0000..0xf37fffff, which the TB520FU lists and caihong does not.
So caihong's MemoryMapLib is a strong starting point for the TB520FU UEFI package, subject to a full diff.
