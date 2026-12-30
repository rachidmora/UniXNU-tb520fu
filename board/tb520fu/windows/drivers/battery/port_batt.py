#!/usr/bin/env python3
# Changes TB710FU-WOA's tb710batt.c for a first TB520FU build: port_batt.py <in> <out>
# Read-only: their driver raises the USB input current limit (up to 3 A, values chosen for their tablet) and offers
# property writes through an IOCTL. Both are switched off until reading has been checked on this tablet.
import sys
s = open(sys.argv[1], 'rb').read()
def sub(old, new):
    global s
    assert s.count(old) == 1, ('tb710batt.c changed', old)
    s = s.replace(old, new)
sub(b'if (usbOn && Ext->TargetUsbIclUa >= 500000u) {', b'if (0 && usbOn && Ext->TargetUsbIclUa >= 500000u) { /* TB520FU: read-only */')
sub(b'if (req.Opcode < 0x30u || req.Opcode > 0x35u) {', b'if (req.Opcode < 0x30u || req.Opcode > 0x35u || (req.Opcode & 1u)) { /* TB520FU: GET only */')
# ntoskrnl.exe does not export IoCreateDeviceSecure (their header says it does). It is code inside wdmsec.lib.
sub(b'#include "tb710_ipcrtr_imu.h"',
    b'#include "tb710_ipcrtr_imu.h"\n'
    b'/* TB520FU */\n'
    b'NTSTATUS WdmlibIoCreateDeviceSecure(PDRIVER_OBJECT, ULONG, PUNICODE_STRING, ULONG, ULONG, BOOLEAN, PUNICODE_STRING, const GUID *, PDEVICE_OBJECT *);\n'
    b'#define IoCreateDeviceSecure WdmlibIoCreateDeviceSecure')
open(sys.argv[2], 'wb').write(s)
