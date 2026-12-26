"""Builds the Windows boot settings file (BCD) for one Windows installation on a GPT disk.

make_gpt_device and HiveBuilder are taken unchanged from deinthoedoka/TB710FU-WOA (MIT, Copyright (c) 2026 TB710FU Windows on ARM
port contributors), packaging/woa-pack/build_direct_stage_a.py. Origin-Commit: 8fa14c359f61d23d89373e99fcbf7c0a1309e008
"""
import struct
import uuid

BOOTMGR = "{9dea862c-5cdd-4e70-acc1-f32b344d4795}"
OSLOADER = "{b012b84d-c47c-4ed5-b722-c0c42163e569}"


def make_gpt_device(disk_guid: uuid.UUID, part_guid: uuid.UUID) -> bytes:
    """Build 88-byte (0x58) BcdDeviceElement for GPT QualifiedPartition."""
    buf = bytearray(0x58)
    struct.pack_into("<I", buf, 0x10, 6)     # DeviceType = QualifiedPartition
    struct.pack_into("<I", buf, 0x18, 0x48)  # Payload size = 72 bytes
    buf[0x20:0x30] = part_guid.bytes_le      # Partition unique GUID
    struct.pack_into("<I", buf, 0x34, 0)     # PartitionStyle = 0 (GPT)
    buf[0x38:0x48] = disk_guid.bytes_le      # Disk GUID
    return bytes(buf)


# Standard Windows BCD security descriptor (116 bytes, from Microsoft bcdedit store)
BCD_SD = bytes.fromhex(
    "0100048048000000580000000000000014000000020034000200000000001800"
    "1900060001020000000000052000000020020000000014003f000f0001010000"
    "0000000512000000010200000000000520000000200200000105000000000005"
    "150000005951b81766725d2564633b0bc1992100"
)


class HiveBuilder:
    """Minimal Windows REGF v1.3 hive builder with valid sk cell & 4KiB hbins."""

    def __init__(self):
        self.buf = bytearray()
        self.cur_hbin_start = 0
        self.sk_off = 0xFFFFFFFF
        self.nk_count = 0
        self._new_hbin()

    def _new_hbin(self):
        self.cur_hbin_start = len(self.buf)
        hdr = bytearray(32)
        struct.pack_into("<4sII", hdr, 0, b"hbin", self.cur_hbin_start, 4096)
        self.buf.extend(hdr)

    def _finish_hbin(self):
        used = len(self.buf) - self.cur_hbin_start
        rem = 4096 - used
        if rem > 0:
            assert rem >= 4
            self.buf.extend(struct.pack("<i", rem))
            self.buf.extend(b"\x00" * (rem - 4))

    def alloc(self, payload: bytes) -> int:
        total = (4 + len(payload) + 7) & ~7
        assert total <= 4096 - 32, f"cell too large for 4KiB hbin: {total}"
        if (len(self.buf) - self.cur_hbin_start) + total > 4096:
            self._finish_hbin()
            self._new_hbin()
        off = len(self.buf)
        self.buf.extend(struct.pack("<i", -total))
        self.buf.extend(payload)
        if total > 4 + len(payload):
            self.buf.extend(b"\x00" * (total - 4 - len(payload)))
        return off

    def add_value(self, name: str, vtype: int, data: bytes) -> int:
        name_b = name.encode("ascii")
        if len(data) <= 4:
            dlen = len(data) | 0x80000000
            doff = struct.unpack("<I", data.ljust(4, b"\x00"))[0]
        else:
            dlen = len(data)
            doff = self.alloc(data)
        vk = struct.pack("<2sHIIIHH", b"vk", len(name_b), dlen, doff, vtype, 1, 0) + name_b
        return self.alloc(vk)

    def add_key(self, name: str, parent_off: int, values: list, subkeys: dict, is_root: bool = False) -> int:
        self.nk_count += 1
        name_b = name.encode("ascii")
        flags = 0x20 | (0x0C if is_root else 0x00)  # KEY_COMP_NAME (+ ROOT)
        max_sub = max((len(s) * 2 for s in subkeys.keys()), default=0)
        max_vname = max((len(vn) * 2 for vn, _, _ in values), default=0)
        max_vdata = max((len(vd) for _, _, vd in values), default=0)
        nk = bytearray(76)
        nk[0:2] = b"nk"
        struct.pack_into("<H", nk, 2, flags)
        struct.pack_into("<Q", nk, 4, 0x01DB000000000000)
        struct.pack_into("<I", nk, 16, parent_off)
        struct.pack_into("<I", nk, 20, len(subkeys))
        struct.pack_into("<I", nk, 28, 0xFFFFFFFF)
        struct.pack_into("<I", nk, 32, 0xFFFFFFFF)  # volatile subkeys
        struct.pack_into("<I", nk, 36, len(values))
        struct.pack_into("<I", nk, 40, 0xFFFFFFFF)
        struct.pack_into("<I", nk, 44, self.sk_off)
        struct.pack_into("<I", nk, 48, 0xFFFFFFFF)  # class
        struct.pack_into("<I", nk, 52, max_sub)
        struct.pack_into("<I", nk, 60, max_vname)
        struct.pack_into("<I", nk, 64, max_vdata)
        struct.pack_into("<H", nk, 72, len(name_b))
        nk.extend(name_b)
        my_off = self.alloc(bytes(nk))

        if is_root:
            sk = struct.pack("<2sHIIII", b"sk", 0, 0, 0, 0, len(BCD_SD)) + BCD_SD
            self.sk_off = self.alloc(sk)
            struct.pack_into("<II", self.buf, self.sk_off + 8, self.sk_off, self.sk_off)
            struct.pack_into("<I", self.buf, my_off + 4 + 44, self.sk_off)

        if values:
            voffs = [self.add_value(vn, vt, vd) for vn, vt, vd in values]
            val_off = self.alloc(b"".join(struct.pack("<I", o) for o in voffs))
            struct.pack_into("<I", self.buf, my_off + 4 + 40, val_off)

        if subkeys:
            sub_items = []
            for sname in sorted(subkeys.keys(), key=lambda s: s.lower()):
                svals, ssubs = subkeys[sname]
                coff = self.add_key(sname, my_off, svals, ssubs, is_root=False)
                sub_items.append((sname, coff))
            lf = bytearray(struct.pack("<2sH", b"lf", len(sub_items)))
            for sname, coff in sub_items:
                hint = sname.encode("ascii")[:4].ljust(4, b"\x00")
                lf.extend(struct.pack("<I4s", coff, hint))
            sub_off = self.alloc(bytes(lf))
            struct.pack_into("<I", self.buf, my_off + 4 + 28, sub_off)

        return my_off

    def build(self, root_name: str, tree: tuple) -> bytes:
        rvals, rsubs = tree
        root_off = self.add_key(root_name, 0xFFFFFFFF, rvals, rsubs, is_root=True)
        struct.pack_into("<I", self.buf, self.sk_off + 16, self.nk_count)
        self._finish_hbin()
        hbin_sz = len(self.buf)

        hdr = bytearray(4096)
        hdr[0:4] = b"regf"
        struct.pack_into("<II", hdr, 4, 1, 1)              # seq1, seq2
        struct.pack_into("<Q", hdr, 12, 0x01DB000000000000) # timestamp
        struct.pack_into("<IIII", hdr, 20, 1, 3, 0, 1)     # v1.3, primary, direct
        struct.pack_into("<III", hdr, 36, root_off, hbin_sz, 1)
        fn = "BCD".encode("utf-16le")
        hdr[48 : 48 + len(fn)] = fn
        ck = 0
        for i in range(0, 508, 4):
            ck ^= struct.unpack_from("<I", hdr, i)[0]
        struct.pack_into("<I", hdr, 508, ck)
        return bytes(hdr) + bytes(self.buf)


def build(disk: uuid.UUID, esp: uuid.UUID, windows: uuid.UUID) -> bytes:
    sz = lambda s: (s + "\0").encode("utf-16le")
    elem = lambda kind, data: ([("Element", kind, data)], {})
    obj = lambda kind, elements: ([], {"Description": ([("Type", 4, struct.pack("<I", kind))], {}), "Elements": ([], elements)})
    q = lambda n: struct.pack("<Q", n)
    manager = {
        "11000001": elem(3, make_gpt_device(disk, esp)), "12000002": elem(1, sz(r"\EFI\Microsoft\Boot\bootmgfw.efi")),
        "12000004": elem(1, sz("Windows Boot Manager")), "12000005": elem(1, sz("en-US")), "23000003": elem(1, sz(OSLOADER)),
        "24000001": elem(7, sz(OSLOADER) + b"\0\0"), "25000004": elem(3, q(0)),
    }
    loader = {
        "11000001": elem(3, make_gpt_device(disk, windows)), "12000002": elem(1, sz(r"\Windows\system32\winload.efi")),
        "12000004": elem(1, sz("Windows 11")), "12000005": elem(1, sz("en-US")),
        "16000049": elem(3, b"\x01"),              # testsigning: our keyboard and touch drivers have a self-made certificate
        "21000001": elem(3, make_gpt_device(disk, windows)), "22000002": elem(1, sz(r"\Windows")),
        "25000020": elem(3, q(0)), "250000c2": elem(3, q(1)),
        "250000e0": elem(3, q(1)),                 # no automatic repair loop: it has no keyboard here
        "16000009": elem(3, b"\x00"),              # recoveryenabled off, for the same reason
    }
    return HiveBuilder().build("BCD00000000", ([], {
        "Description": ([("KeyName", 1, sz("BCD00000001")), ("System", 4, struct.pack("<I", 1))], {}),
        "Objects": ([], {BOOTMGR: obj(0x10100002, manager), OSLOADER: obj(0x10200003, loader)})}))
