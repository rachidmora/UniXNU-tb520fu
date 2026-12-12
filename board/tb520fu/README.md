# TB520FU board notes (Lenovo Yoga Pad Pro 12.7, SM8650)

Status: **documentation only. Nothing here has been built, flashed or booted on a TB520FU.**
No board profile, driver or firmware package for this board exists yet. This file records the
hardware facts known from a working mainline-Linux device tree
(`rachidmora/tb520fu-linux`, `kernel/dts/sm8650-lenovo-tb520fu.dts`, running on kernel 7.3.6),
set against what the TB710FU port hardcodes. It is the input for a future `board/tb520fu` profile.

Upstream discussion: limingerf/UniXNU-tb710fu issue #2. The upstream author's answers:
a new board profile is needed (not a toggle); panel, backlight and amplifier values are hardcoded
in per-package headers; the TB710FU UEFI package cannot be reused for a first boot (hardcoded
memory ranges and firmware addresses); U-Boot is not a supported boot path; bring up a serial
console first, with ramoops/pstore as fallback.

## Shared with TB710FU (expected to carry over, unverified here)

- SoC family SM8650 (CPU, GIC, UFS, PMK8550/PM8550 power family via ADSP GLINK)
- Adreno 750 GPU (GMU firmware `gen70900`)
- Novatek NT36532 touch on `spi@a90000`
- WCN7850 Wi-Fi (PCIe) and Bluetooth

## Differences that need TB520FU values

| Area | TB710FU (as hardcoded) | TB520FU (from Linux DTS) |
|---|---|---|
| Panel | 11.1", 3200x2000, `lenovo,nt36532-wqhd` | 12.7", 2944x1840, Tianma NT36532, DSC video mode (`lapis_tianma_nt36532_dsc_3k_video`) |
| Splash framebuffer | n/a (check upstream) | `0xd5100000`, size `0x02b00000`, 2944x1840, stride 11776 bytes, `a8r8g8b8` |
| Backlight | two Silergy SY7758, I2C `0x2e` on i2c6 / i2c2 | two Kinetic KTZ8866, I2C `0x11`, one on `i2c@a98000` (HWEN GPIO 82) and one on `i2c@a9c000`; 6 current sinks, max brightness 2047, default 1027 |
| Speaker amps | four AW88461 at `0x34..0x37` on `i2c_hub_4` | six AW88461: on `i2c@a98000` at `0x34` (ch0), `0x35` (ch4), `0x36` (ch2), reset GPIO 128; on `i2c@a9c000` at `0x34` (ch1), `0x35` (ch3), `0x36` (ch5), reset GPIO 28; firmware `aw882xx_acf.bin` |
| USB-C | not listed | PS5169 retimer at `0x30` on `i2c@a98000`; one USB-C port; pogo-pin keyboard folio on a serial port that also switches VBUS |
| Camera PMIC | not listed | WL2868C at `0x2f` on `i2c@a98000`, enable GPIO 5 |
| Other | n/a | Goodix `gf3626` fingerprint reader; Lenovo pen with its own battery |

## RAM map seen by Linux (kernel 7.3.6, `free` reports 14 GiB total)

`System RAM` ranges from `/proc/iomem` on a 16 GB TB520FU:

| Range | Size |
|---|---|
| `816e0000-819fffff` | ~3 MiB |
| `81cf5000-81cfffff` | ~44 KiB |
| `81f20000-8249ffff` | ~5.5 MiB |
| `84a00000-86afffff` | 33 MiB |
| `a1f80000-a1ffffff` | 512 KiB |
| `a2400000-d4e22fff` | ~812 MiB |
| `d7c00000-d7ffffff` | 4 MiB |
| `e1bb0000-f37fffff` | ~284 MiB |
| `fc800000-ff7fffff` | 48 MiB |
| `ffe00000-ffffffff` | 2 MiB |
| `880000000-8af6fffff` | ~759 MiB |
| `8b0000000-8b8efffff` | ~143 MiB |
| `8c0000000-bffffffff` | 13 GiB (`0x340000000`) |

The largest contiguous run starts at `0x8c0000000`, the same start address as the TB710FU
5 GiB window (`0x8C0000000` + `0x140000000`), but it is 13 GiB on this board. These are the
ranges Linux maps; firmware-held memory that Linux never sees is not shown. The TB710FU
`owned_memory_size` is derived from that board's 8 GiB map, so it must be recomputed here.

## Still unknown (needed before a profile can be written)

- Which RAM ranges the firmware reserves beyond what Linux sees, and the `owned_memory_*`
  values for DarwinBoot. TB710FU's values must not be copied (see the RAM map below).
- UEFI platform package for this board (firmware load addresses, `fd_base`).
- Which of the shared drivers read the tables above at run time and which hardcode them
  (see the upstream author's answer: per-package headers).
- A working serial/CDC console path on this board.

## Not claimed

No stage above "device tree facts collected from Linux" is claimed. Native compile, prelink,
hardware boot and macOS userspace are all unverified for TB520FU.
