/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * TB520FU bring-up aid: show which Qualcomm services exist right before HWIODxe starts.
 * One 100 px square per service on row y=240, redrawn every 100 ms until the firmware halts:
 *   green = LocateProtocol finds it, red = missing.
 * Left to right: [0] 9e61de7c (Env?)  [1] 88e71196 (DAL?)  [2] ae37b942 (HWIO depex)  [3] f4e5c7d0 (Smem)
 */
#include <Uefi.h>
#include <Protocol/GraphicsOutput.h>
#include <Library/BaseLib.h>
#include <Library/DebugLib.h>
#include <Library/UefiBootServicesTableLib.h>

STATIC EFI_GUID mProbe[] = {
  { 0x9e61de7c, 0x9927, 0x4f28, { 0x9f, 0x3d, 0x32, 0x07, 0x05, 0xd8, 0x18, 0x01 } },
  { 0x88e71196, 0x80d3, 0x4548, { 0x4c, 0xf2, 0x39, 0x77, 0xd7, 0x93, 0xd4, 0x11 } },
  { 0xae37b942, 0x457f, 0x4c91, { 0xa1, 0x96, 0xd9, 0x66, 0x9f, 0xd3, 0x47, 0xa3 } },
  { 0xf4e5c7d0, 0xd239, 0x47cb, { 0xaa, 0xcd, 0x7f, 0x66, 0xef, 0x76, 0x32, 0x38 } },
};

STATIC VOID EFIAPI
Redraw (EFI_EVENT Event, VOID *Context)
{
  EFI_GRAPHICS_OUTPUT_PROTOCOL *Gop;
  EFI_GRAPHICS_OUTPUT_BLT_PIXEL P;
  VOID *Dummy;
  UINTN I;

  if (EFI_ERROR (gBS->LocateProtocol (&gEfiGraphicsOutputProtocolGuid, NULL, (VOID **)&Gop))) {
    return;
  }
  for (I = 0; I < ARRAY_SIZE (mProbe); I++) {
    BOOLEAN Found = !EFI_ERROR (gBS->LocateProtocol (&mProbe[I], NULL, &Dummy));
    P.Red = Found ? 0 : 255; P.Green = Found ? 255 : 0; P.Blue = 0; P.Reserved = 0;
    Gop->Blt (Gop, &P, EfiBltVideoFill, 0, 0, I * 120, 240, 100, 100, 0);
  }
}

EFI_STATUS EFIAPI
PadProtoProbeEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EFI_EVENT Event;

  Redraw (NULL, NULL);
  if (!EFI_ERROR (gBS->CreateEvent (EVT_TIMER | EVT_NOTIFY_SIGNAL, TPL_CALLBACK, Redraw, NULL, &Event))) {
    gBS->SetTimer (Event, TimerPeriodic, 1000000);
  }
  return EFI_SUCCESS;
}
