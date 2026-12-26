/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * Leaves the UFS controller quiet when Windows takes over: all interrupt sources off, all pending status bits cleared.
 * Fact from TB710FU-WOA (MIT), 0002-mu-basecore-tb710fu.patch, ShellUfsQuiesceOnEbs: the stock UFSDxe leaves UFSHC.IE set, and
 * Microsoft's storufs.sys then waits minutes for link queries and stays in the slowest gear. Only the two host registers are written;
 * no command is sent to the storage.
 */
#include <Uefi.h>
#include <Library/BaseLib.h>
#include <Library/DebugLib.h>
#include <Library/IoLib.h>
#include <Library/UefiBootServicesTableLib.h>

#define UFS_HC  0x01D84000UL
#define UFS_IS  0x20U
#define UFS_IE  0x24U

STATIC EFI_EVENT mExitEvent;

STATIC VOID EFIAPI
UfsQuiet (EFI_EVENT Event, VOID *Context)
{
  MmioWrite32 (UFS_HC + UFS_IE, 0);
  MmioWrite32 (UFS_HC + UFS_IS, 0xFFFFFFFF);
  MemoryFence ();
}

EFI_STATUS EFIAPI
PadUfsHandoffEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EFI_STATUS Status;

  Status = gBS->CreateEvent (EVT_SIGNAL_EXIT_BOOT_SERVICES, TPL_CALLBACK, UfsQuiet, NULL, &mExitEvent);
  DEBUG ((DEBUG_ERROR, "UFSHANDOFF: exit event: %r\n", Status));
  return Status;
}
