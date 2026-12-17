# TB520FU values measured under stock Android (root, 2026-12-17)

Source: `/proc/iomem` and `/sys/firmware/fdt` read as root on the tablet. Read-only dump; nothing flashed.
The FDT is the base Qualcomm tree (model "Qualcomm Technologies, Inc. Lapis QRD", pineapple/SM8650); the board overlay is applied by ABL.

## System RAM ranges (Android)
816e0000-819fffff, 81cf5000-81cfffff, 81f20000-8249ffff, 82800000-847fffff, 84a00000-86afffff,
a1f80000-a1ffffff, a2400000-d4e22fff, d5100000-d7ffffff, e1bb0000-ff7fffff, ffe00000-ffffffff,
880000000-8af6fffff, 8b0000000-8b8efffff, 8c0000000-bffffefff (~13 GiB)

Big window matches the Linux map (0x8c0000000..0xbffffffff). caihong uses a 0xa00000000 / 8 GiB primary window, so it cannot be copied.

## Continuous splash (framebuffer)
`cont_splash_region`: reg = <0x0 0xd5100000 0x0 0x2b00000>  (matches the Linux dts)

## Other
GPU: qcom,gpu-model = "Adreno750v2". Reserved-memory list (gunyah, aop, smem, mpss, ipa, qseecom ...) is in the stock FDT; full list still to be transcribed.

Status: measured, not yet used by any build.
