#!/usr/bin/env python3
"""Wait for the TB520FU UEFI log USB device (1209:0001), read its log, print it.
Run BEFORE `fastboot boot`. Needs pyusb + libusb (apt: python3-usb)."""
import struct, sys, time
import usb.core, usb.util

BULK_IN, CHUNK, LIMIT = 0x81, 4096, 256 * 1024
end = time.monotonic() + 120
dev = None
print("waiting for USB device 1209:0001 ...", flush=True)
while time.monotonic() < end and dev is None:
    dev = usb.core.find(idVendor=0x1209, idProduct=0x0001)
    time.sleep(0.05)
if dev is None:
    sys.exit("no USB log device appeared in 120 s")
print("found:", dev.product, dev.serial_number, flush=True)
usb.util.claim_interface(dev, 0)

def read(n):
    stop = time.monotonic() + 13
    while time.monotonic() < stop:
        d = bytes(dev.read(BULK_IN, n, timeout=2000))
        if d:
            return d
    raise TimeoutError("log read timed out")

magic, size = struct.unpack("<8sI", read(12))
if magic != b"PADLOG01" or size > LIMIT:
    sys.exit(f"bad header {magic!r} {size}")
data = b"".join(read(min(CHUNK, size - o)) for o in range(0, size, CHUNK))
open("tb520fu-fw.log", "wb").write(data)
print(f"saved {len(data)} bytes to tb520fu-fw.log")
