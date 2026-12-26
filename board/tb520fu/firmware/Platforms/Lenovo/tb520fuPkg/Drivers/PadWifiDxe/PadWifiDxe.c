/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * Starts the Wi-Fi chip (WCN7850 behind PCIe 0) for an installed Windows, as TB710FU-WOA does on the same SoC.
 *
 * Runs once, when UFSDxe has brought up the internal storage (the clock and power drivers are ready then). Only if the chip answers on
 * PCIe are the PCIe and interrupt devices added to ACPI. Otherwise Windows does not know about them and starts as without this driver:
 * it would hang on the configuration space of a link that is off. Nothing is written to any storage.
 */
#include <Uefi.h>
#include <Pi/PiDxeCis.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/DxeServicesTableLib.h>
#include <Library/PrintLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Protocol/AcpiTable.h>
#include <Protocol/BlockIo.h>
#include <Protocol/SimpleFileSystem.h>
#include "Tb710PcieBringUp.h"
#include "WifiAcpiTables.h"

STATIC VOID     *mFsRegistration;
STATIC BOOLEAN  mDone;

STATIC BOOLEAN
UfsFileSystem (VOID)
{
  EFI_HANDLE *Handles = NULL;
  EFI_BLOCK_IO_PROTOCOL *Block;
  UINTN Count = 0;
  UINTN Index;
  BOOLEAN Found = FALSE;

  if (EFI_ERROR (gBS->LocateHandleBuffer (ByProtocol, &gEfiSimpleFileSystemProtocolGuid, NULL, &Count, &Handles))) {
    return FALSE;
  }
  for (Index = 0; Index < Count; Index++) {
    // the RAM disk has blocks of 512 bytes, the UFS of 4096
    if (!EFI_ERROR (gBS->HandleProtocol (Handles[Index], &gEfiBlockIoProtocolGuid, (VOID **)&Block)) && (Block->Media->BlockSize == 4096)) {
      Found = TRUE;
    }
  }
  gBS->FreePool (Handles);
  return Found;
}

STATIC EFI_STATUS
AddTables (VOID)
{
  EFI_ACPI_TABLE_PROTOCOL *Acpi;
  EFI_STATUS Status;
  UINTN Mcfg = 0;
  UINTN Ssdt = 0;

  Status = gBS->LocateProtocol (&gEfiAcpiTableProtocolGuid, NULL, (VOID **)&Acpi);
  if (EFI_ERROR (Status)) {
    return Status;
  }
  Status = Acpi->InstallAcpiTable (Acpi, (VOID *)mWifiMcfg, sizeof (mWifiMcfg), &Mcfg);
  if (EFI_ERROR (Status)) {
    return Status;
  }
  Status = Acpi->InstallAcpiTable (Acpi, (VOID *)mWifiSsdt, sizeof (mWifiSsdt), &Ssdt);
  if (EFI_ERROR (Status)) {
    Acpi->UninstallAcpiTable (Acpi, Mcfg);
  }
  return Status;
}

STATIC VOID EFIAPI
FileSystemReady (EFI_EVENT Event, VOID *Context)
{
  EFI_STATUS Status;
  UINTN Index;

  if (mDone || !UfsFileSystem ()) {
    return;
  }
  mDone = TRUE;
  Print (L"TB520FU: starting the Wi-Fi chip ...\n");
  if (TbPcie0BringUp ()) {
    Status = AddTables ();
    Print (L"TB520FU: Wi-Fi chip is ON, tables for Windows: %r\n", Status);
    gBS->Stall (2000000);
    return;
  }
  // Show the log for a photo, a piece at a time because Print has a limited buffer.
  Print (L"TB520FU: Wi-Fi chip does NOT answer. Windows starts without it. Take a photo of this:\n");
  for (Index = 0; Index < mTbLogLen; Index += 100) {
    Print (L"%.*a", 100, mTbLogBuf + Index);
  }
  gBS->Stall (20000000);
}

EFI_STATUS EFIAPI
PadWifiEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EfiCreateProtocolNotifyEvent (&gEfiSimpleFileSystemProtocolGuid, TPL_CALLBACK, FileSystemReady, NULL, &mFsRegistration);
  return EFI_SUCCESS;
}
