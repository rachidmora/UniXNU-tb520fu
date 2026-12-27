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
#include <Library/UefiBootServicesTableLib.h>
#include <Library/UefiLib.h>
#include <Protocol/LoadedImage.h>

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

STATIC VOID
StartAdsp (VOID)
{
  PAD_PIL_PROTOCOL *Pil = NULL;
  EFI_STATUS Status;

  Status = gBS->LocateProtocol (&mPilGuid, NULL, (VOID **)&Pil);
  if (EFI_ERROR (Status) || Pil == NULL || Pil->ProcessPilImageExt == NULL) {
    Print (L"ADSP: no PIL protocol (%r)\n", Status);
  } else {
    Print (L"ADSP: starting...\n");
    gBS->SetWatchdogTimer (60, 0, 0, NULL);
    Status = Pil->ProcessPilImageExt (L"FULL_ADSP");
    gBS->SetWatchdogTimer (300, 0, 0, NULL);
    Print (L"ADSP: start returned %r\n", Status);
  }
  DEBUG ((DEBUG_ERROR, "PadAdspDxe: ADSP start returned %r\n", Status));
  gBS->Stall (8000000);  // long enough to read or photograph the result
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
