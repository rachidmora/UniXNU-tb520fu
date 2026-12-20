#!/usr/bin/env python3
"""Mirror every SerialPortWrite byte into the Linux ramoops console zone (0xA2080000).
The stock FDT and the Linux dts both reserve ramoops at 0xA2000000 (dump 0x80000, console 0x180000).
After any reset, Linux shows the firmware log as /sys/fs/pstore/console-ramoops-0. Idempotent."""
import re, sys
path = sys.argv[1]
s = open(path, newline='').read()
if 'RamoopsMirror' in s:
    print('already patched'); sys.exit(0)
helper = r'''
// TB520FU: copy firmware text into the ramoops console zone so Linux can read it after a reset.
#define RM_BASE 0xA2080000ULL
#define RM_CAP  (0x180000 - 12)
STATIC VOID RamoopsMirror (IN UINT8 *Buffer, IN UINTN NumberOfBytes)
{
  volatile UINT32 *H = (volatile UINT32 *)RM_BASE;
  volatile UINT8  *D = (volatile UINT8 *)(RM_BASE + 12);
  UINT32           Len;
  UINTN            I;

  if (Buffer == NULL || NumberOfBytes == 0) return;
  Len = H[2];
  if (H[0] != 0x43474244 || H[1] != Len || Len > RM_CAP ||
      (NumberOfBytes >= 7 && Buffer[0] == 'P' && Buffer[1] == 'r' && Buffer[2] == 'o' &&
       Buffer[3] == 'j' && Buffer[4] == 'e' && Buffer[5] == 'c' && Buffer[6] == 't')) {
    H[0] = 0x43474244; Len = 0;                 // new boot: fresh log
  }
  for (I = 0; I < NumberOfBytes && Len < RM_CAP; I++) D[Len++] = Buffer[I];
  H[1] = Len;                                   // start == size: linear, no wrap
  H[2] = Len;
}
'''
m = re.search(r'#include "Font\.h"[^\n]*\n', s)
if not m: sys.exit('Font.h include not found')
s = s[:m.end()] + helper + s[m.end():]
m = re.search(r'SerialPortWrite\s*\(\s*IN UINT8\s*\*Buffer,\s*IN UINTN\s+NumberOfBytes\s*\)\s*\{', s)
if not m: sys.exit('SerialPortWrite not found')
s = s[:m.end()] + '\n  RamoopsMirror (Buffer, NumberOfBytes);' + s[m.end():]
open(path, 'w', newline='').write(s)
print('patched', path)
