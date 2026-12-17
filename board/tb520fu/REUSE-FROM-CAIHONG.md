# What TB520FU can reuse from UniXNU-caihong (OnePlus Pad, OPD2404)

Documentation only. Nothing here is built, booted or verified on a TB520FU.
Source: breezeczz/UniXNU-caihong (board.toml, porting.toml, dts/opd2404.dts), read 2026-12-16.

| Item | caihong (OPD2404) | TB520FU (this repo) | Reuse |
|---|---|---|---|
| SoC | SM8650 | SM8650 | yes, same SoC patches |
| Board profile style | `board.toml` + `porting.toml`, soc_source sm8550 dtsi | none yet | copy the structure |
| RAM | 16 GiB, 14.33 GiB usable, primary window at 0xa00000000 (8 GiB) | ~14 GiB, largest run 0x8c0000000..0xbffffffff (13 GiB) | window values must be re-measured, not copied |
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
