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

## Reserved-memory regions (stock FDT, base tree; reg = base, size)
gunyah_hyp 80000000 e00000 | cpusys_vm 80e00000 400000 | xbl_aop_merged 81a00000 260000 | aop_cmd_db 81c60000 20000
aop_tme_uefi_merged 81c80000 74000 | chipinfo 81cf4000 1000 | smem 81d00000 200000 | adsp_mhi 81f00000 20000
pvmfw 824a0000 100000 | global_sync 82600000 100000 | tz_stat 82700000 100000 | qdss 82800000 2000000
qlink_logging 84800000 200000 | mpss_dsm 86b00000 4900000 | mpss_dsm_2 8b400000 800000 | mpss 8bc00000 f400000
q6_mpss_dtb 9b000000 80000 | ipa_fw 9b080000 10000 | ipa_gsi 9b090000 a000 | gpu_micro_code 9b09a000 2000
lost_reg 9b09c000 4000 | spss_region 9b0a0000 1e0000 | spu_tz_shared 9b280000 60000 | spu_modem_shared 9b2e0000 20000
camera 9b300000 800000 | video 9bb00000 800000 | cvp 9c300000 700000 | cdsp 9ca00000 1400000
q6_cdsp_dtb 9de00000 80000 | q6_adsp_dtb 9de80000 80000 | adsp_slpi 9df00000 4080000
tz_merged d8000000 800000 | hwfence_shbuf d4e23000 2dd000 | trust_ui_vm f3800000 4400000 | oem_vm f7c00000 4c00000
llcc_lpi ff800000 600000 | ramoops a2000000 400000 | cont_splash d5100000 2b00000

Note: stock already defines a 4 MiB ramoops region at 0xa2000000. That is the pstore fallback the TB710FU author suggested for debugging without serial.

## Partition table of /dev/block/sda (sgdisk, 4096-byte sectors, 2026-12-23, read-only)
60884992 sectors = 232.3 GiB, no free space. Names and first/last LBA:
proinfo 6-773 | lenovolock 774-901 | lenovocust 902-77701 | lenovoraw 77702-81797 | ssd 81798-81799 | persist 81800-89991
misc 89992-90247 | keystore 90248-90375 | frp 90376-90503 | super 90504-5857671 (22 GiB) | vbmeta_system_a 5857672-5857687
vbmeta_system_b 5857688-5857703 | metadata 5857704-5874087 | rawdump 5874088-5939623 | pstoredump 5939624-5972391
userdata 5972392-33621759 (105.5 GiB, Android data) | linux 33621760-60884986 (104 GiB, type 8300, Debian)
Boot partitions (boot_a/b, uefi, vendor_boot ...) are on other LUNs and are not in this table.
Decision still open (needs the owner's explicit OK before anything is written): where macOS lives
(shrink linux, use userdata, or RAM-disk payload only).

## CPU (read as root on the tablet, 2026-12-23)
present 0-7, online 0-7. /proc/cpuinfo "CPU part": 2x 0xd80 (Cortex-A520), 5x 0xd81 (Cortex-A720), 1x 0xd82 (Cortex-X4).
So all 8 SM8650 cores are enabled. TB710FU's hardware.toml lists only 6 MPIDRs (0x000,0x300,0x400,0x500,0x600,0x700):
the TB520FU board file must list 8. Expected MPIDRs from mainline sm8650.dtsi: 0x000,0x100 (A520), 0x200..0x600 (A720), 0x700 (X4);
[measured] CONFIRMED from /sys/firmware/devicetree/base/cpus: cpu@0,100,200,300,400,500,600,700. First-boot args keep smp=1, so this matters for the ADT cpu list, not for core bring-up.
