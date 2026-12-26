/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * Prepares the UFS for an installed Windows. Two steps, both after TB710FU-WOA (MIT), 0002-mu-basecore-tb710fu.patch
 * (ShellUfsArmPowerOnWp, ShellUfsQuiesceOnEbs), which does the same on the same SoC:
 *
 * 1. As soon as a file system is there (UFSDxe has started the chip), set the UFS flag fPowerOnWPEn. The units that the chip
 *    vendor configured for it (bLUWriteProtect = 1: LUN 1-4, the boot and system units) then refuse every write until the chip is
 *    powered off or reset. LUN 0 (Windows, Linux, Android data) and LUN 5 stay writable. Nothing is stored permanently.
 * 2. At ExitBootServices, switch off and clear the interrupt sources that UFSDxe leaves on; Microsoft's storufs.sys needs that.
 *
 * If the flag does not read back as set, the tablet restarts at ExitBootServices: Windows never gets the storage unlocked.
 */
#include <Uefi.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/CacheMaintenanceLib.h>
#include <Library/DebugLib.h>
#include <Library/IoLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Library/UefiRuntimeServicesTableLib.h>
#include <Protocol/BlockIo.h>
#include <Protocol/SimpleFileSystem.h>

#define UFS_HC       0x01D84000UL
#define UFS_CAP      0x00U
#define UFS_IS       0x20U
#define UFS_IE       0x24U
#define UFS_HCE      0x34U
#define UFS_UTRLBA   0x50U
#define UFS_UTRLBAU  0x54U
#define UFS_UTRLDBR  0x58U
#define UFS_UTRLCLR  0x5CU
#define UFS_UTRLRSR  0x60U
#define UFS_UTRLCNR  0x64U

#define RSP          512U       // response UPIU in the command page
#define PRDT         1024U
#define TAG          0x5AU
#define QUERY_READ   0x01U
#define QUERY_WRITE  0x81U
#define READ_DESC    0x01U
#define READ_FLAG    0x05U
#define SET_FLAG     0x06U
#define IDN_UNIT     0x02U      // unit descriptor
#define IDN_POWER_ON_WP  0x03U
#define UNIT_WRITE_PROTECT  5U  // offset of bLUWriteProtect

STATIC EFI_EVENT mExitEvent;
STATIC EFI_EVENT mFsEvent;
STATIC VOID *mFsRegistration;
STATIC EFI_PHYSICAL_ADDRESS mPage;
STATIC BOOLEAN mDone;
STATIC BOOLEAN mLocked;

/* One query request in the last request slot, polled. Out: 45 descriptor bytes or NULL; Flag: flag value or NULL. */
STATIC EFI_STATUS
UfsQuery (UINT8 Function, UINT8 Opcode, UINT8 Idn, UINT8 Index, UINT8 *Out, UINT8 *Flag)
{
  UINT32 Slot = MmioRead32 (UFS_HC + UFS_CAP) & 0x1F;
  UINT64 List = LShiftU64 (MmioRead32 (UFS_HC + UFS_UTRLBAU), 32) | MmioRead32 (UFS_HC + UFS_UTRLBA);
  volatile UINT32 *Trd = (volatile UINT32 *)(UINTN)(List + Slot * 32);
  UINT8 *Upiu = (UINT8 *)(UINTN)mPage;
  UINT8 *Rsp = Upiu + RSP;
  UINT32 Wait;

  if ((List == 0) || ((List & 0x3FF) != 0) || ((MmioRead32 (UFS_HC + UFS_HCE) & 1) == 0) ||
      ((MmioRead32 (UFS_HC + UFS_UTRLRSR) & 1) == 0) || (MmioRead32 (UFS_HC + UFS_UTRLDBR) != 0)) {
    return EFI_NOT_READY;
  }

  ZeroMem (Upiu, EFI_PAGE_SIZE);
  Upiu[0] = 0x16;                                   // QUERY REQUEST
  Upiu[3] = TAG;
  Upiu[5] = Function;
  Upiu[12] = Opcode;
  Upiu[13] = Idn;
  Upiu[14] = Index;
  Upiu[19] = (Out != NULL) ? 45 : 0;
  Trd[0] = 0x10000000;                              // UFS storage, no data, no interrupt
  Trd[1] = 0;
  Trd[2] = 0x0F;                                    // status: not completed
  Trd[3] = 0;
  Trd[4] = (UINT32)mPage;
  Trd[5] = (UINT32)RShiftU64 (mPage, 32);
  Trd[6] = (512U >> 2) | ((RSP >> 2) << 16);
  Trd[7] = (PRDT >> 2) << 16;
  WriteBackInvalidateDataCacheRange (Upiu, EFI_PAGE_SIZE);
  WriteBackInvalidateDataCacheRange ((VOID *)(UINTN)Trd, 32);
  MemoryFence ();
  MmioWrite32 (UFS_HC + UFS_UTRLDBR, 1U << Slot);
  for (Wait = 0; (Wait < 200000) && ((MmioRead32 (UFS_HC + UFS_UTRLDBR) & (1U << Slot)) != 0); Wait++) {
    gBS->Stall (5);
  }
  if ((MmioRead32 (UFS_HC + UFS_UTRLDBR) & (1U << Slot)) != 0) {
    MmioWrite32 (UFS_HC + UFS_UTRLCLR, ~(1U << Slot));
    return EFI_TIMEOUT;
  }
  MmioWrite32 (UFS_HC + UFS_UTRLCNR, 1U << Slot);
  MmioWrite32 (UFS_HC + UFS_IS, 1);
  WriteBackInvalidateDataCacheRange (Upiu, EFI_PAGE_SIZE);
  WriteBackInvalidateDataCacheRange ((VOID *)(UINTN)Trd, 32);
  if (((Trd[2] & 0xFF) != 0) || (Rsp[0] != 0x36) || (Rsp[3] != TAG) || (Rsp[6] != 0) || (Rsp[12] != Opcode) || (Rsp[13] != Idn)) {
    return EFI_DEVICE_ERROR;
  }
  if (Out != NULL) {
    CopyMem (Out, Rsp + 32, 45);
  }
  if (Flag != NULL) {
    *Flag = Rsp[23];
  }
  return EFI_SUCCESS;
}

/* TRUE only when the flag was read back as set and LUN 0 is not one of the locked units. */
STATIC BOOLEAN
LockUnits (VOID)
{
  UINT8 Unit[45];
  UINT8 Protect[6];
  UINT8 Flag = 0;
  UINT8 Lun;
  EFI_STATUS Status = EFI_SUCCESS;

  for (Lun = 0; Lun < 6; Lun++) {
    Status = UfsQuery (QUERY_READ, READ_DESC, IDN_UNIT, Lun, Unit, NULL);
    if (EFI_ERROR (Status) || (Unit[1] != IDN_UNIT) || (Unit[2] != Lun)) {
      Print (L"TB520FU: storage unit %d cannot be read: %r\n", Lun, Status);
      return FALSE;
    }
    Protect[Lun] = Unit[UNIT_WRITE_PROTECT];
  }
  Print (L"TB520FU: lockable units (1 = yes): %d %d %d %d %d %d\n", Protect[0], Protect[1], Protect[2], Protect[3], Protect[4], Protect[5]);
  if ((Protect[0] != 0) || (Protect[1] != 1) || (Protect[2] != 1) || (Protect[3] != 1) || (Protect[4] != 1)) {
    return FALSE;
  }
  Status = UfsQuery (QUERY_READ, READ_FLAG, IDN_POWER_ON_WP, 0, NULL, &Flag);
  if (!EFI_ERROR (Status) && (Flag != 1)) {
    Status = UfsQuery (QUERY_WRITE, SET_FLAG, IDN_POWER_ON_WP, 0, NULL, NULL);
    if (!EFI_ERROR (Status)) {
      Status = UfsQuery (QUERY_READ, READ_FLAG, IDN_POWER_ON_WP, 0, NULL, &Flag);
    }
  }
  if (EFI_ERROR (Status) || (Flag != 1)) {
    Print (L"TB520FU: lock failed: %r, flag %d\n", Status, Flag);
    return FALSE;
  }
  return TRUE;
}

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
    if (!EFI_ERROR (gBS->HandleProtocol (Handles[Index], &gEfiBlockIoProtocolGuid, (VOID **)&Block)) && (Block->Media->BlockSize == 4096)) {
      Found = TRUE;
    }
  }
  gBS->FreePool (Handles);
  return Found;
}

STATIC VOID EFIAPI
FileSystemReady (EFI_EVENT Event, VOID *Context)
{
  // U-Boot leaves the chip running, and UFSDxe resets it later, which would clear the flag. Only a file system on a disk with
  // 4096-byte blocks (the RAM disk has 512) proves that UFSDxe is in charge.
  if (mDone || !UfsFileSystem () || ((MmioRead32 (UFS_HC + UFS_HCE) & 1) == 0) || ((MmioRead32 (UFS_HC + UFS_UTRLRSR) & 1) == 0)) {
    return;
  }
  mDone = TRUE;
  mLocked = LockUnits ();
  Print (mLocked ? L"TB520FU: boot and system units are LOCKED until power-off\n" : L"TB520FU: NOT LOCKED. Windows will not be started.\n");
  DEBUG ((DEBUG_ERROR, "UFSHANDOFF: locked=%d\n", mLocked));
  gBS->Stall (4000000);
}

STATIC VOID EFIAPI
UfsQuiet (EFI_EVENT Event, VOID *Context)
{
  UINT8 Flag = 1;

  // Ask once more, unless UFSDxe has already stopped the controller in its own exit handler.
  if (mLocked && !EFI_ERROR (UfsQuery (QUERY_READ, READ_FLAG, IDN_POWER_ON_WP, 0, NULL, &Flag)) && (Flag != 1)) {
    mLocked = FALSE;
  }
  if (!mLocked) {
    gRT->ResetSystem (EfiResetCold, EFI_SECURITY_VIOLATION, 0, NULL);
    CpuDeadLoop ();
  }
  MmioWrite32 (UFS_HC + UFS_IE, 0);
  MmioWrite32 (UFS_HC + UFS_IS, 0xFFFFFFFF);
  MemoryFence ();
}

EFI_STATUS EFIAPI
PadUfsHandoffEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EFI_STATUS Status;

  mPage = 0xFFFFFFFF;
  Status = gBS->AllocatePages (AllocateMaxAddress, EfiBootServicesData, 1, &mPage);
  ASSERT_EFI_ERROR (Status);
  if (EFI_ERROR (Status)) {
    return Status;
  }
  Status = gBS->CreateEvent (EVT_SIGNAL_EXIT_BOOT_SERVICES, TPL_CALLBACK, UfsQuiet, NULL, &mExitEvent);
  ASSERT_EFI_ERROR (Status);
  mFsEvent = EfiCreateProtocolNotifyEvent (&gEfiSimpleFileSystemProtocolGuid, TPL_CALLBACK, FileSystemReady, NULL, &mFsRegistration);
  DEBUG ((DEBUG_ERROR, "UFSHANDOFF: ready, exit event %r\n", Status));
  return Status;
}
