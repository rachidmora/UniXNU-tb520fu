# TB520FU backlight, audio and touch values (from kernel/dts/sm8650-lenovo-tb520fu.dts)

Read from the working Linux device tree. Not tested on macOS.

## Backlight: two Kinetic KTZ8866
- i2c@a98000, address 0x11: primary; enable GPIO 82; 6 current sinks; max brightness 2047; default 1027; LCD bias enabled
- i2c@a9c000, address 0x11: secondary chip (companion of the primary); 6 current sinks; max 2047
- TB710FU uses two SY7758 chips instead, so its backlight driver cannot be used unchanged. caihong also uses two KTZ8866.

## Audio: six Awinic AW88461 (firmware `aw882xx_acf.bin`, already on the VPS in fw.tar.gz)
- i2c@a98000: 0x34 channel 0 (AW0), 0x35 channel 4 (AW4), 0x36 channel 2 (AW2); reset GPIO 128
- i2c@a9c000: 0x34 channel 1 (AW1), 0x35 channel 3 (AW3), 0x36 channel 5 (AW5); reset GPIO 28
- TB710FU has four AW88461; caihong has six AW88261. Same vendor, different count/variant.

## Touch and pen: Novatek NT36532 over SPI
- spi@a90000 (same SPI controller address TB710FU uses), chip select 0, up to 9.6 MHz
- reset GPIO 161, interrupt GPIO 162
- supplies: vdd from l14b (3.2 V), vio from l12b (1.8 V)
- coordinate range 18400 x 29440, axes swapped, Y inverted; pen supported (Lenovo Tab Pen Plus)
- firmware `novatek_ts_fw.bin` (vendor)

## Other (for later)
Wi-Fi WCN7850 (wlan-enable GPIO 16, bt-enable GPIO 17); retimer PS5169 @0x30; camera PMIC @0x2f (enable GPIO 5); fingerprint Goodix (reset GPIO 91); GPU zap `gen70900_zap.mbn`.
