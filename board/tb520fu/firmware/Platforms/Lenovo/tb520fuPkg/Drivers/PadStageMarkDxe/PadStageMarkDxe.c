/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * TB520FU bring-up aid: show on the GOP framebuffer that DXE is alive.
 *  - top bar grows 40 px every second (heartbeat; stops if the firmware hangs/crashes)
 *  - red square  = EndOfDxe reached
 *  - green square = ReadyToBoot (BDS) reached
 *  - blue square = this driver was loaded and found a GOP
 */
#include <Uefi.h>
#include <Guid/EventGroup.h>
#include <Protocol/GraphicsOutput.h>
#include <Library/BaseLib.h>
#include <Library/DebugLib.h>
#include <Library/UefiBootServicesTableLib.h>

STATIC UINTN mTicks;

STATIC VOID
Fill (UINT8 R, UINT8 G, UINT8 B, UINTN X, UINTN Y, UINTN W, UINTN H)
{
  EFI_GRAPHICS_OUTPUT_PROTOCOL *Gop;
  EFI_GRAPHICS_OUTPUT_BLT_PIXEL P;

  if (EFI_ERROR (gBS->LocateProtocol (&gEfiGraphicsOutputProtocolGuid, NULL, (VOID **)&Gop))) {
    return;
  }
  if (X + W > Gop->Mode->Info->HorizontalResolution) {
    if (X >= Gop->Mode->Info->HorizontalResolution) return;
    W = Gop->Mode->Info->HorizontalResolution - X;
  }
  P.Red = R; P.Green = G; P.Blue = B; P.Reserved = 0;
  Gop->Blt (Gop, &P, EfiBltVideoFill, 0, 0, X, Y, W, H, 0);
}

STATIC VOID EFIAPI
Tick (EFI_EVENT Event, VOID *Context)
{
  mTicks++;
  Fill (255, 255, 255, 0, 0, mTicks * 40, 40);
}

STATIC VOID EFIAPI
OnEndOfDxe (EFI_EVENT Event, VOID *Context)
{
  Fill (255, 0, 0, 0, 80, 100, 100);
}

STATIC VOID EFIAPI
OnReadyToBoot (EFI_EVENT Event, VOID *Context)
{
  Fill (0, 255, 0, 120, 80, 100, 100);
}

EFI_STATUS EFIAPI
PadStageMarkEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EFI_EVENT Event;

  Fill (0, 0, 255, 240, 80, 100, 100);
  if (!EFI_ERROR (gBS->CreateEvent (EVT_TIMER | EVT_NOTIFY_SIGNAL, TPL_CALLBACK, Tick, NULL, &Event))) {
    gBS->SetTimer (Event, TimerPeriodic, 10000000);
  }
  gBS->CreateEventEx (EVT_NOTIFY_SIGNAL, TPL_CALLBACK, OnEndOfDxe, NULL, &gEfiEndOfDxeEventGroupGuid, &Event);
  gBS->CreateEventEx (EVT_NOTIFY_SIGNAL, TPL_CALLBACK, OnReadyToBoot, NULL, &gEfiEventReadyToBootGuid, &Event);
  return EFI_SUCCESS;
}
