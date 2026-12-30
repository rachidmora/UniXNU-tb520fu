/* SPDX-License-Identifier: BSD-2-Clause-Patent
 * Starts the ADSP (battery, charger, USB-C power and audio processor) with the stock Qualcomm PILDxe just before the
 * Windows boot manager runs, as TB710FU-WOA does on the same SoC. Windows cannot start it itself.
 *
 * It wraps StartImage and acts once, for the image whose debug record names bootmgfw.pdb. That call is made at
 * TPL_APPLICATION with the internal storage connected, which PILDxe needs to read the firmware. Nothing is written.
 */
#include <Uefi.h>
#include <Library/BaseLib.h>
#include <Library/BaseMemoryLib.h>
#include <Library/DebugLib.h>
#include <Library/DevicePathLib.h>
#include <Library/IoLib.h>
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Protocol/BlockIo.h>
#include <Protocol/LoadedImage.h>
#include <Protocol/PartitionInfo.h>
#include <Protocol/SimpleFileSystem.h>

typedef struct {
  UINT64 Revision;
  EFI_STATUS (EFIAPI *ProcessPilImageExt)(CONST CHAR16 *ImageName);
} PAD_PIL_PROTOCOL;

STATIC EFI_GUID         mPilGuid = { 0x1f4f1da3, 0x4d8d, 0x4894, { 0xba, 0x2a, 0x13, 0xd3, 0x20, 0x7f, 0x97, 0x39 } };
STATIC EFI_IMAGE_START  mStartImage;
STATIC BOOLEAN          mDone;

STATIC BOOLEAN
IsWindowsBootManager (EFI_HANDLE Handle)
{
  STATIC CONST CHAR8 Name[] = "bootmgfw.pdb";
  EFI_LOADED_IMAGE_PROTOCOL *Image;
  CONST UINT8 *Base;
  UINT64 Offset;

  if (EFI_ERROR (gBS->HandleProtocol (Handle, &gEfiLoadedImageProtocolGuid, (VOID **)&Image)) || Image->ImageBase == NULL) {
    return FALSE;
  }
  // the file name in the load path, for a boot manager whose debug record is not loaded
  if (Image->FilePath != NULL && DevicePathType (Image->FilePath) == MEDIA_DEVICE_PATH &&
      DevicePathSubType (Image->FilePath) == MEDIA_FILEPATH_DP) {
    CONST CHAR16 *File = ((FILEPATH_DEVICE_PATH *)Image->FilePath)->PathName;
    for (; *File != L'\0'; File++) {
      CONST CHAR16 *Want = L"bootmgfw";
      UINTN Index = 0;
      while (Want[Index] != L'\0' && (File[Index] | 0x20) == Want[Index]) {
        Index++;
      }
      if (Want[Index] == L'\0') {
        return TRUE;
      }
    }
  }
  Base = Image->ImageBase;
  for (Offset = 0; Offset + sizeof (Name) - 1 <= Image->ImageSize; Offset++) {
    if (Base[Offset] == 'b' && CompareMem (Base + Offset, Name, sizeof (Name) - 1) == 0) {
      return TRUE;
    }
  }
  return FALSE;
}

// Nothing is written on these partitions, so there is nothing to flush; the locked unit would refuse the command.
STATIC EFI_STATUS EFIAPI
NoFlush (IN EFI_BLOCK_IO_PROTOCOL *This)
{
  return EFI_SUCCESS;
}

// Opens every storage volume (PILDxe needs a mounted one) and shows what it can read on the firmware partitions.
STATIC VOID
ShowFirmwareVolumes (VOID)
{
  STATIC CONST CHAR16 *Files[] = { L"\\image\\adsp_dtb.mdt", L"\\image\\adsp.mdt" };
  EFI_HANDLE *Handles = NULL;
  UINTN Count = 0;
  UINTN Index;
  UINTN File;
  UINTN Found = 0;

  if (!EFI_ERROR (gBS->LocateHandleBuffer (AllHandles, NULL, NULL, &Count, &Handles))) {
    for (Index = 0; Index < Count; Index++) {
      gBS->ConnectController (Handles[Index], NULL, NULL, TRUE);
    }
    gBS->FreePool (Handles);
  }
  Handles = NULL;
  if (EFI_ERROR (gBS->LocateHandleBuffer (ByProtocol, &gEfiPartitionInfoProtocolGuid, NULL, &Count, &Handles))) {
    Print (L"ADSP: no partitions visible\n");
    return;
  }
  for (Index = 0; Index < Count; Index++) {
    EFI_PARTITION_INFO_PROTOCOL *Info;
    EFI_SIMPLE_FILE_SYSTEM_PROTOCOL *Fs;
    EFI_FILE_PROTOCOL *Root;
    EFI_STATUS Status;

    if (EFI_ERROR (gBS->HandleProtocol (Handles[Index], &gEfiPartitionInfoProtocolGuid, (VOID **)&Info)) ||
        Info->Type != PARTITION_TYPE_GPT ||
        (StrnCmp (Info->Info.Gpt.PartitionName, L"modem_a", 36) != 0 &&
         StrnCmp (Info->Info.Gpt.PartitionName, L"modem_b", 36) != 0)) {
      continue;
    }
    Found++;
    // The UFS lock makes this unit refuse writes and cache flushes, and the FAT driver flushes whenever it opens or
    // closes something (Device Error). Mount the partition again as read-only, with a flush that does nothing.
    {
      EFI_BLOCK_IO_PROTOCOL *Block;
      if (!EFI_ERROR (gBS->HandleProtocol (Handles[Index], &gEfiBlockIoProtocolGuid, (VOID **)&Block)) && (Block->FlushBlocks != NoFlush)) {
        Block->FlushBlocks = NoFlush;
        Block->Media->ReadOnly = TRUE;
        gBS->DisconnectController (Handles[Index], NULL, NULL);
        gBS->ConnectController (Handles[Index], NULL, NULL, TRUE);
      }
    }
    Status = gBS->HandleProtocol (Handles[Index], &gEfiSimpleFileSystemProtocolGuid, (VOID **)&Fs);
    if (!EFI_ERROR (Status)) {
      Status = Fs->OpenVolume (Fs, &Root);
    }
    Print (L"ADSP: %.36s v2 volume %r\n", Info->Info.Gpt.PartitionName, Status);
    if (EFI_ERROR (Status)) {
      continue;
    }
    for (File = 0; File < sizeof (Files) / sizeof (Files[0]); File++) {
      EFI_FILE_PROTOCOL *Handle;
      Status = Root->Open (Root, &Handle, (CHAR16 *)Files[File], EFI_FILE_MODE_READ, 0);
      Print (L"ADSP:   %s %r\n", Files[File], Status);
      if (!EFI_ERROR (Status)) {
        Handle->Close (Handle);
      }
    }
    Root->Close (Root);
  }
  Print (L"ADSP: modem partitions found: %d\n", (UINT32)Found);
  gBS->FreePool (Handles);
}

// Keeps the result on screen until a key is pressed, at most two minutes.
STATIC VOID
WaitForReader (VOID)
{
  EFI_EVENT Events[2];
  UINTN Which;

  Print (L"ADSP: take a photo now, then press a volume key (or wait 2 minutes)\n");
  if (gST->ConIn == NULL || EFI_ERROR (gBS->CreateEvent (EVT_TIMER, TPL_APPLICATION, NULL, NULL, &Events[1]))) {
    gBS->Stall (30000000);
    return;
  }
  gBS->Stall (2000000);
  gST->ConIn->Reset (gST->ConIn, FALSE);  // drop keys pressed earlier
  Events[0] = gST->ConIn->WaitForKey;
  gBS->SetTimer (Events[1], TimerRelative, 1200000000ULL);
  gBS->WaitForEvent (2, Events, &Which);
  gBS->CloseEvent (Events[1]);
}

#if PAD_WINDOWS_USB
#define DWC3_BASE      0x0A600000
#define DWC3_GCTL      (DWC3_BASE + 0xC110)
#define DWC3_GSNPSID   (DWC3_BASE + 0xC120)
#define DWC3_PRTCAP    (3U << 12)
#define DWC3_HOST      (1U << 12)

// The firmware leaves the USB-C controller in device mode (fastboot). Windows only drives it as a host.
STATIC VOID
SwitchUsbToHost (VOID)
{
  UINT32 Id;
  UINT32 Before;

  Print (L"USB: reading the controller...\n");
  Id = MmioRead32 (DWC3_GSNPSID);
  Before = MmioRead32 (DWC3_GCTL);
  Print (L"USB: id %08x xhci %08x gctl %08x\n", Id, MmioRead32 (DWC3_BASE), Before);
  if ((Id >> 16) != 0x5533 && (Id >> 16) != 0x3331 && (Id >> 16) != 0x3332) {
    Print (L"USB: not the expected controller, left unchanged\n");
    return;
  }
  MmioWrite32 (DWC3_GCTL, (Before & ~DWC3_PRTCAP) | DWC3_HOST);
  gBS->Stall (100000);
  Print (L"USB: host mode, gctl %08x\n", MmioRead32 (DWC3_GCTL));
}
#endif

STATIC VOID
StartAdsp (VOID)
{
  PAD_PIL_PROTOCOL *Pil = NULL;
  EFI_STATUS Status;

  if (gST->ConOut != NULL) {
    gST->ConOut->ClearScreen (gST->ConOut);
  }
  ShowFirmwareVolumes ();
  Status = gBS->LocateProtocol (&mPilGuid, NULL, (VOID **)&Pil);
  if (EFI_ERROR (Status) || Pil == NULL || Pil->ProcessPilImageExt == NULL) {
    Print (L"ADSP: no PIL protocol (%r)\n", Status);
  } else {
    Print (L"ADSP: starting...\n");
    gBS->SetWatchdogTimer (60, 0, 0, NULL);
    Status = Pil->ProcessPilImageExt (L"FULL_ADSP");
    gBS->SetWatchdogTimer (300, 0, 0, NULL);
    Print (L"ADSP: start returned %r\n", Status);
    // The loader's debug output scrolls the first report away: show it again, below the result.
    ShowFirmwareVolumes ();
  }
  DEBUG ((DEBUG_ERROR, "PadAdspDxe: ADSP start returned %r\n", Status));
#if PAD_WINDOWS_USB
  SwitchUsbToHost ();
#endif
  WaitForReader ();
}

STATIC EFI_STATUS EFIAPI
PadStartImage (EFI_HANDLE Handle, UINTN *ExitDataSize, CHAR16 **ExitData)
{
  if (!mDone) {
    BOOLEAN Windows = IsWindowsBootManager (Handle);
    // DEBUG goes to the screen on this firmware: shows that the hook runs and what it saw
    DEBUG ((DEBUG_ERROR, "PadAdspDxe: StartImage, windows=%d\n", Windows));
    if (Windows) {
      mDone = TRUE;
      StartAdsp ();
    }
  }
  return mStartImage (Handle, ExitDataSize, ExitData);
}

EFI_STATUS EFIAPI
PadAdspEntry (EFI_HANDLE ImageHandle, EFI_SYSTEM_TABLE *SystemTable)
{
  DEBUG ((DEBUG_ERROR, "PadAdspDxe: loaded\n"));
  mStartImage = gBS->StartImage;
  gBS->StartImage = PadStartImage;
  gBS->Hdr.CRC32 = 0;
  gBS->CalculateCrc32 (&gBS->Hdr, gBS->Hdr.HeaderSize, &gBS->Hdr.CRC32);
  return EFI_SUCCESS;
}
