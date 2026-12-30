#!/usr/bin/env python3
"""Minimal ACPI tables for the first Windows PE start on the TB520FU: FACP, APIC, GTDT, DSDT.

Structure and field values follow deinthoedoka/TB710FU-WOA (MIT), bootloader/acpi-tools/p1_fix/gen_tables.py, which boots
Windows on the same SoC. Difference: all 8 cores are listed (MPIDR 0x000..0x700, read from the TB520FU's own devicetree).
The DSDT describes only the CPUs and the keyboard cover (TBKB0520, windows/drivers/tb520pogo) and the touchscreen (TBTP0520, windows/drivers/tb520touch). UFS is left out on purpose: Windows PE must not be able to touch the internal storage.
A second file, DSDT-storage.aml, adds the UFS controller for the Windows that is installed on its own partition. Only the UEFI build
mode "windows" uses it. The device is a copy of TB710FU-WOA's UFS0 (inbox storufs.sys): QCOM24A5, 0x1D84000 length 0x15000, GSIV 297.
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


def name(key, value):
    return b"\x08" + key + value


def device(key, body):
    body = key + body
    return b"\x5b\x82" + package_length(len(body)) + body


def ufs():
    crs = struct.pack("<BHBII", 0x86, 9, 1, 0x01D84000, 0x15000)       # Memory32Fixed, read/write
    crs += struct.pack("<BHBBI", 0x89, 6, 0x01, 1, 297)                # Interrupt: consumer, level, active high, exclusive
    crs += b"\x79\x00"
    buffer = b"\x0a" + bytes([len(crs)]) + crs
    unit = device(b"DEV0", name(b"_ADR", b"\x0a\x08") + name(b"_RMV", b"\x00"))
    return device(b"UFS0", name(b"_HID", b"\x0dQCOM24A5\x00") + name(b"_UID", b"\x00") + name(b"_CCA", b"\x01") +
                  name(b"_CRS", b"\x11" + package_length(len(buffer)) + buffer) + unit)


def buttons():
    """Power key interrupt (SPMI arbiter, GSIV 513, level, wake), as PON0 in TB710FU-WOA; driver tb710keys, ACPI\\TB710001."""
    crs = struct.pack("<BHBBI", 0x89, 6, 0x11, 1, 513) + b"\x79\x00"
    return device(b"PON0", name(b"_HID", b"\x0dTB710001\x00") + name(b"_UID", b"\x00") +
                  name(b"_CRS", b"\x11" + package_length(len(crs) + 2) + b"\x0a" + bytes([len(crs)]) + crs))


def usb():
    """USB-C controller as plain xHCI, resources as USB0 in TB710FU-WOA (same SoC). PadAdspDxe switches it to host."""
    crs = struct.pack("<BHBII", 0x86, 9, 1, 0x0A600000, 0x000FC100)     # Memory32Fixed, read/write
    crs += struct.pack("<BHBBI", 0x89, 6, 0x09, 1, 165) + b"\x79\x00"   # Interrupt: level, active high, shared
    return device(b"USB0", name(b"_HID", b"\x0dPNP0D10\x00") + name(b"_UID", b"\x00") + name(b"_CCA", b"\x00") +
                  name(b"_CRS", b"\x11" + package_length(len(crs) + 2) + b"\x0a" + bytes([len(crs)]) + crs))


def gpu():
    """Adreno 750 and display engine, resources and order as GPU0 in TB710FU-WOA (GSIV 332); driver in drivers/gpu."""
    crs = b""
    for base, length in ((0x03D00000, 0x40000), (0x03D6A000, 0x26000), (0x03D90000, 0xA000), (0x03D9E000, 0x2000),
                         (0x03DA0000, 0x40000), (0x0AE00000, 0xB0000), (0x0AF00000, 0x20000)):
        crs += struct.pack("<BHBII", 0x86, 9, 1, base, length)         # Memory32Fixed, read/write
    crs += struct.pack("<BHBBI", 0x89, 6, 0x01, 1, 332) + b"\x79\x00"  # Interrupt: level, active high, exclusive
    return device(b"GPU0", name(b"_HID", b"\x0dQCOM0750\x00") + name(b"_CID", b"\x0dTB710GPU\x00") +
                  name(b"_UID", b"\x00") + name(b"_CCA", b"\x00") +
                  name(b"_CRS", b"\x11" + package_length(len(crs) + 2) + b"\x0a" + bytes([len(crs)]) + crs))


def integer(v):
    if v < 2:
        return bytes([v])
    for prefix, size in ((0x0A, 1), (0x0B, 2), (0x0C, 4)):
        if v < 1 << (8 * size):
            return bytes([prefix]) + v.to_bytes(size, "little")
    raise ValueError(v)


def package(items):
    body = bytes([len(items)]) + b"".join(items)
    return b"\x12" + package_length(len(body)) + body


def register(space, width, access, address):
    """ResourceTemplate () { Register (...) } as a buffer."""
    res = struct.pack("<BHBBBBQ", 0x82, 12, space, width, 0, access, address) + b"\x79\x00"
    body = b"\x0a" + bytes([len(res)]) + res
    return b"\x11" + package_length(len(body)) + body


def lpi(uid):
    """CPU idle states: WFI and core power collapse (PSCI 0x40000004), values as in TB710FU-WOA (same SoC)."""
    residency, latency, label = (6700, 750, b"Silver.PC") if uid < 2 else (8136, 1200, b"Gold.PC") if uid < 7 \
        else (7480, 1200, b"Prime.PC")
    empty = register(0x00, 0, 0, 0)

    def state(numbers, entry, text):
        return package([integer(n) for n in numbers] + [register(0x7F, 0x20, 0x03, entry), empty, empty,
                                                       b"\x0d" + text + b"\x00"])
    return package([integer(0), integer(0), integer(2), state((1, 1, 1, 0, 0, 0), 0xFFFFFFFF, b"WFI"),
                    state((residency, latency, 1, 1, 0, 0), 0x40000004, label)])


def dsdt(storage=False, usb_host=False, idle=False):
    devices = b""
    for uid in range(len(MPIDRS)):
        body = b"CPU%X" % uid + b"\x08_HID\x0dACPI0007\x00" + b"\x08_UID\x0c" + struct.pack("<I", uid)
        if idle:
            body += name(b"_LPI", lpi(uid))
        devices += b"\x5b\x82" + package_length(len(body)) + body
    body = b"KBD0" + b"\x08_HID\x0dTBKB0520\x00" + b"\x08_UID\x00"
    devices += b"\x5b\x82" + package_length(len(body)) + body
    body = b"TCH0" + b"\x08_HID\x0dTBTP0520\x00" + b"\x08_UID\x00"
    devices += b"\x5b\x82" + package_length(len(body)) + body
    if storage:
        devices += ufs()
        devices += buttons()
        devices += gpu()
    if usb_host:
        devices += usb()
    body = b"\\_SB_" + devices
    return table(b"DSDT", 2, b"\x10" + package_length(len(body)) + body)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", required=True, type=Path)
    out = p.parse_args().out
    out.mkdir(parents=True, exist_ok=True)
    for name, data in (("FACP", fadt()), ("APIC", madt()), ("GTDT", gtdt()), ("DSDT", dsdt()), ("DSDT-storage", dsdt(True)), ("DSDT-usb", dsdt(True, True)),
                       ("DSDT-idle", dsdt(True, True, True))):
        assert sum(data) % 256 == 0 and struct.unpack_from("<I", data, 4)[0] == len(data), name
        (out / f"{name}.aml").write_bytes(data)
        print(name, len(data), "bytes, checksum ok")


if __name__ == "__main__":
    main()
