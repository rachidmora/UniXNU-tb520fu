/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * Publishes the disk image that U-Boot loaded into the "WinPE_Disk" memory region as a read-only disk.
 * The image is a GPT disk with one FAT32 partition (windows/make-winpe-img.sh). Internal storage is not involved.
 */
#include <Uefi.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/MemoryMapHelperLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Protocol/BlockIo.h>
#include <Protocol/DevicePath.h>

#define DISK_BLOCK  512U

#pragma pack(1)
typedef struct {
  MEDIA_RAM_DISK_DEVICE_PATH Ram;
  EFI_DEVICE_PATH_PROTOCOL   End;
} WINPE_DEVICE_PATH;
#pragma pack()

STATIC UINT8 *mDisk;
STATIC EFI_BLOCK_IO_MEDIA mMedia;
STATIC WINPE_DEVICE_PATH mPath = {
  {
    { MEDIA_DEVICE_PATH, MEDIA_RAM_DISK_DP,
      { (UINT8)sizeof (MEDIA_RAM_DISK_DEVICE_PATH), (UINT8)(sizeof (MEDIA_RAM_DISK_DEVICE_PATH) >> 8) } },
  },
  { END_DEVICE_PATH_TYPE, END_ENTIRE_DEVICE_PATH_SUBTYPE, { sizeof (EFI_DEVICE_PATH_PROTOCOL), 0 } }
};

STATIC EFI_STATUS EFIAPI
DiskReset (EFI_BLOCK_IO_PROTOCOL *This, BOOLEAN Extended)
{
  return EFI_SUCCESS;
}

STATIC EFI_STATUS EFIAPI
DiskRead (EFI_BLOCK_IO_PROTOCOL *This, UINT32 MediaId, EFI_LBA Lba, UINTN Bytes, VOID *Buffer)
{
  if (MediaId != mMedia.MediaId) {
    return EFI_MEDIA_CHANGED;
  }
  if (Buffer == NULL) {
    return EFI_INVALID_PARAMETER;
  }
  if (Bytes % DISK_BLOCK != 0) {
    return EFI_BAD_BUFFER_SIZE;
  }
  if ((Lba > mMedia.LastBlock) || (Bytes / DISK_BLOCK > mMedia.LastBlock - Lba + 1)) {
    return EFI_INVALID_PARAMETER;
  }
  CopyMem (Buffer, mDisk + Lba * DISK_BLOCK, Bytes);
  return EFI_SUCCESS;
}

STATIC EFI_STATUS EFIAPI
DiskWrite (EFI_BLOCK_IO_PROTOCOL *This, UINT32 MediaId, EFI_LBA Lba, UINTN Bytes, VOID *Buffer)
{
  return EFI_WRITE_PROTECTED;
}

STATIC EFI_STATUS EFIAPI
DiskFlush (EFI_BLOCK_IO_PROTOCOL *This)
{
  return EFI_SUCCESS;
}

STATIC EFI_BLOCK_IO_PROTOCOL mBlockIo = {
  EFI_BLOCK_IO_PROTOCOL_REVISION, &mMedia, DiskReset, DiskRead, DiskWrite, DiskFlush
};

EFI_STATUS EFIAPI
PadWinPeDiskEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  EFI_MEMORY_REGION_DESCRIPTOR Region;
  EFI_STATUS Status;
  EFI_HANDLE Handle = NULL;
  UINT64 LastLba;
  UINT64 End;

  Status = LocateMemoryRegionByName ("WinPE_Disk", &Region);
  if (EFI_ERROR (Status)) {
    DEBUG ((DEBUG_ERROR, "WINPE: no memory region: %r\n", Status));
    return Status;
  }

  // GPT header in block 1; its AlternateLBA is the last block of the disk.
  mDisk = (UINT8 *)(UINTN)Region.Address;
  if (CompareMem (mDisk + DISK_BLOCK, "EFI PART", 8) != 0) {
    DEBUG ((DEBUG_ERROR, "WINPE: no disk image at 0x%lx\n", (UINT64)Region.Address));
    return EFI_NOT_FOUND;
  }
  LastLba = ReadUnaligned64 ((CONST UINT64 *)(mDisk + DISK_BLOCK + 32));
  if ((LastLba < 34) || (LastLba >= Region.Length / DISK_BLOCK)) {
    DEBUG ((DEBUG_ERROR, "WINPE: bad disk size, last block 0x%lx\n", LastLba));
    return EFI_VOLUME_CORRUPTED;
  }

  mMedia.MediaId      = 1;
  mMedia.MediaPresent = TRUE;
  mMedia.ReadOnly     = TRUE;
  mMedia.BlockSize    = DISK_BLOCK;
  mMedia.LastBlock    = LastLba;

  End = Region.Address + (LastLba + 1) * DISK_BLOCK - 1;
  WriteUnaligned64 ((UINT64 *)&mPath.Ram.StartingAddr[0], Region.Address);
  WriteUnaligned64 ((UINT64 *)&mPath.Ram.EndingAddr[0], End);
  CopyGuid (&mPath.Ram.TypeGuid, &gEfiVirtualDiskGuid);

  Status = gBS->InstallMultipleProtocolInterfaces (&Handle, &gEfiDevicePathProtocolGuid, &mPath,
                                                   &gEfiBlockIoProtocolGuid, &mBlockIo, NULL);
  DEBUG ((DEBUG_ERROR, "WINPE: disk 0x%lx-0x%lx: %r\n", (UINT64)Region.Address, End, Status));
  return Status;
}
