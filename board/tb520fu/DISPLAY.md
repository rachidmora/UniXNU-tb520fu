# TB520FU display values (from the working Linux driver, kernel/drivers/panel-novatek-nt36523.c)

Correction: the panel is a **bonded dual-DSI** DSC video panel, not single-DSI. That is the same link type as caihong's dual-DSI panel.

- Panel IC: Novatek NT36532, two variants in the Linux driver: Tianma and BOE (`lapis_*_nt36532_dsc_3k_video`)
- Active: 2944 x 1840, 120 Hz default, 60 Hz and 30 Hz via longer vertical front porch
- Pixel clock: 831972 kHz (120 Hz mode)
- Horizontal: active 2944, front porch 278, sync 32, back porch 128 (total 3382); per link 1472 / 139 / 16 / 64
- Vertical: active 1840, front porch 26, sync 2, back porch 182 (total 2050)
- 60 Hz: vfp 2076 (vtotal 4100); 30 Hz: vfp 6176 (vtotal 8200); same link clock
- Physical size: 274 x 171 mm (about 273 dpi)
- DSI: 4 lanes, RGB101010 in the driver; DSC picture width 2944, slice width 736
- Splash framebuffer: 0xd5100000, size 0x2b00000, a8r8g8b8, stride 11776 bytes (2944 x 4)

TB710FU hardcodes its 3200x2000 timings, EDID and dpi in package/GopDisplayStart.cpp and GopDisplayLayout.h. A TB520FU build needs those values replaced with the ones above, and the first test should use the splash framebuffer the bootloader already set up.

Status: values read from source. Not tested on macOS. Which panel variant (Tianma or BOE) a given unit has is not yet confirmed.

## Confirmed by the user (2026-12-17)
Panel variant on this unit: **Tianma** (`lapis_tianma_nt36532_dsc_3k_video`, reset GPIO 133).
