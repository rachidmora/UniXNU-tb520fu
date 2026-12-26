#!/usr/bin/env python3
"""Minimal ACPI tables for the first Windows PE start on the TB520FU: FACP, APIC, GTDT, DSDT.

Structure and field values follow deinthoedoka/TB710FU-WOA (MIT), bootloader/acpi-tools/p1_fix/gen_tables.py, which boots
Windows on the same SoC. Difference: all 8 cores are listed (MPIDR 0x000..0x700, read from the TB520FU's own devicetree).
The DSDT describes only the CPUs and the keyboard cover (TBKB0520, windows/drivers/tb520pogo) and the touchscreen (TBTP0520, windows/drivers/tb520touch). UFS is left out on purpose: Windows PE must not be able to touch the internal storage.
"""
import argparse
import struct
from pathlib import Path

OEM_ID, OEM_TABLE, CREATOR = b"LENOVO", b"TB520FU ", b"TB52"
MPIDRS = [i << 8 for i in range(8)]
GICD_BASE, GICR_BASE, GICR_STRIDE = 0x17100000, 0x17180000, 0x40000
TIMER_SEC, TIMER_NS, TIMER_VIRT, TIMER_HYP = 29, 30, 27, 26
TIMER_FLAGS = 0x06                       # level, active low, always on
PMU_GSIV, VGIC_GSIV = 23, 25
EFFICIENCY = [0, 0, 1, 1, 1, 1, 1, 2]    # 2x A520, 5x A720, 1x X4


def table(signature, revision, body):
    data = bytearray(struct.pack("<4sIBB6s8sI4sI", signature, 36 + len(body), revision, 0, OEM_ID, OEM_TABLE, 1, CREATOR, 1))
    data += body
    data[9] = -sum(data) & 0xFF
    return bytes(data)


def fadt():
    b = bytearray(276 - 36)
    b[45 - 36] = 8                                        # tablet
    struct.pack_into("<HH", b, 96 - 36, 0xFFFF, 0xFFFF)   # no C2/C3
    struct.pack_into("<I", b, 112 - 36, 1 << 20 | 1 << 21)  # hardware reduced, low-power S0 capable
    struct.pack_into("<H", b, 129 - 36, 1)                # PSCI, SMC conduit
    b[131 - 36] = 3
    return table(b"FACP", 6, b)


def madt():
    b = bytearray(8)
    for uid, mpidr in enumerate(MPIDRS):
        e = bytearray(80)
        e[0:2] = 0x0B, 80
        struct.pack_into("<III", e, 4, uid, uid, 1)
        struct.pack_into("<I", e, 0x14, PMU_GSIV)
        struct.pack_into("<I", e, 0x38, VGIC_GSIV)
        # Explicit redistributor per core and no discovery structure, as in the APIC.aml that TB710FU-WOA ships:
        # the 0x40000 stride is not the architectural one.
        struct.pack_into("<Q", e, 0x3C, GICR_BASE + (mpidr >> 8) * GICR_STRIDE)
        struct.pack_into("<Q", e, 0x44, mpidr)
        e[0x4C] = EFFICIENCY[uid]
        b += e
    b += struct.pack("<BBHIQIB3x", 0x0C, 24, 0, 0, GICD_BASE, 0, 3)
    return table(b"APIC", 5, b)


def gtdt():
    none = 0xFFFFFFFFFFFFFFFF
    b = struct.pack("<QI8IQIIII", none, 0, TIMER_SEC, TIMER_FLAGS, TIMER_NS, TIMER_FLAGS, TIMER_VIRT, TIMER_FLAGS,
                    TIMER_HYP, TIMER_FLAGS, none, 0, 0, 0, 0)
    return table(b"GTDT", 3, b)


def package_length(content):
    if content + 1 < 64:
        return bytes([content + 1])
    total = content + 2
    assert total < 4096
    return bytes([0x40 | total & 0xF, total >> 4])


def dsdt():
    devices = b""
    for uid in range(len(MPIDRS)):
        body = b"CPU%X" % uid + b"\x08_HID\x0dACPI0007\x00" + b"\x08_UID\x0c" + struct.pack("<I", uid)
        devices += b"\x5b\x82" + package_length(len(body)) + body
    body = b"KBD0" + b"\x08_HID\x0dTBKB0520\x00" + b"\x08_UID\x00"
    devices += b"\x5b\x82" + package_length(len(body)) + body
    body = b"TCH0" + b"\x08_HID\x0dTBTP0520\x00" + b"\x08_UID\x00"
    devices += b"\x5b\x82" + package_length(len(body)) + body
    body = b"\\_SB_" + devices
    return table(b"DSDT", 2, b"\x10" + package_length(len(body)) + body)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", required=True, type=Path)
    out = p.parse_args().out
    out.mkdir(parents=True, exist_ok=True)
    for name, data in (("FACP", fadt()), ("APIC", madt()), ("GTDT", gtdt()), ("DSDT", dsdt())):
        assert sum(data) % 256 == 0 and struct.unpack_from("<I", data, 4)[0] == len(data), name
        (out / f"{name}.aml").write_bytes(data)
        print(name, len(data), "bytes, checksum ok")


if __name__ == "__main__":
    main()
