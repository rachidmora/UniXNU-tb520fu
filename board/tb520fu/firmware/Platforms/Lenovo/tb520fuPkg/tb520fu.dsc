##
#
#  Copyright (c) 2011 - 2022, ARM Limited. All rights reserved.
#  Copyright (c) 2014, Linaro Limited. All rights reserved.
#  Copyright (c) 2015 - 2020, Intel Corporation. All rights reserved.
#  Copyright (c) 2018, Bingxing Wang. All rights reserved.
#  Copyright (c) Microsoft Corporation.
#
#  SPDX-License-Identifier: BSD-2-Clause-Patent
#
##

################################################################################
#
# Defines Section - statements that will be processed to create a Makefile.
#
################################################################################
[Defines]
  PLATFORM_NAME                  = tb520fu
  PLATFORM_GUID                  = 3E5A7C91-8B2D-4F46-9A15-C7D0E62F4B83
  PLATFORM_VERSION               = 0.1
  DSC_SPECIFICATION              = 0x00010005
  DEFINE PAD_PROBE_RESET         = 0
  DEFINE PAD_PROBE_HARDWARE_WATCHDOG = 0
  DEFINE PAD_PROBE_HANDOFF_WATCHDOG = 0
  DEFINE PAD_PROBE_EXCEPTION_RESET = 0
  DEFINE PAD_PROBE_EXCEPTION_DELAY = 8
  DEFINE PAD_PROBE_EXCEPTION_IMAGE = 0
  DEFINE PAD_PROBE_EXCEPTION_FV_INDEX = 0
  DEFINE PAD_PROBE_EXCEPTION_SPMI  = 0
  DEFINE PAD_PROBE_RAMDISK_STATE  = 0
  DEFINE PAD_PROBE_UFS_READ       = 0
  DEFINE PAD_PROBE_UFS_EARLY      = 0
  DEFINE PAD_PROBE_UFS_GOP        = 0
  DEFINE PAD_DISPLAY_HANDOFF     = 0
  DEFINE PAD_NATIVE_DISPLAY      = 0
  DEFINE PAD_LATE_NATIVE_DISPLAY = 0
  DEFINE PAD_DISPLAY_CLOCK_VOTE  = 0
  DEFINE PAD_SPLASH_RAIL_VOTE    = 0
  DEFINE PAD_TRACE_DISPLAY_CLOCK = 0
  DEFINE PAD_KEEP_FIRMWARE_DISPLAY = 0
  DEFINE PAD_PANEL_ALPHA_PATTERN = 0
  DEFINE PAD_PROBE_UFS_FAT        = 0
  DEFINE PAD_PROBE_XNU_PAGES      = 0
  DEFINE PAD_PROBE_USB_LOG       = 0
  DEFINE PAD_STAGE_MARKS         = 0
  DEFINE PAD_KEYS                = 0
  DEFINE PAD_UFS_CHAIN           = 0
  DEFINE PAD_PROTO_PROBE         = 0
  DEFINE PAD_PROBE_OUTPUT        = Build/tb520fuProbePkg
  DEFINE PAD_RAMDISK_ONLY        = 0
  DEFINE PAD_STORAGE             = 0
  DEFINE PAD_ACPI                = 0
  DEFINE PAD_WINDOWS_UFS         = 0
  DEFINE PAD_WINDOWS_WIFI        = 0
  DEFINE PAD_WINDOWS_ADSP        = 0
  DEFINE PAD_WINDOWS_USB         = 0
  DEFINE PAD_CHARGER_ADSP        = 0
  DEFINE PAD_UFS_BOOT            = 0
  DEFINE PAD_UFS_STOCK_HEAP       = 0
!if $(PAD_PROBE_RESET) == 1
  OUTPUT_DIRECTORY               = $(PAD_PROBE_OUTPUT)
!else
  OUTPUT_DIRECTORY               = Build/tb520fuPkg
!endif
  SUPPORTED_ARCHITECTURES        = AARCH64
  BUILD_TARGETS                  = RELEASE|DEBUG
  SKUID_IDENTIFIER               = DEFAULT
  FLASH_DEFINITION               = tb520fuPkg/tb520fu.fdf
!if $(PAD_NATIVE_DISPLAY) == 1
  USE_CUSTOM_DISPLAY_DRIVER      = 1
!else
  USE_CUSTOM_DISPLAY_DRIVER      = 0
!endif

  #
  # 0 = SM8650-AA
  # 1 = SM8650-Q-AA
  # 2 = SM8650-AB
  # 3 = SM8650-Q-AB
  # 4 = SM8650-AC
  #
  SOC_TYPE                       = 2

!include LanaiPkg/LanaiPkg.dsc.inc

!if $(PAD_RAMDISK_ONLY) == 1 || ($(PAD_UFS_BOOT) == 1 && $(PAD_UFS_STOCK_HEAP) == 0)
[BuildOptions]
  *_*_AARCH64_CC_FLAGS = -DPAD_CAPTURED_RAM_BANK=1 -DPAD_WINPE=$(PAD_ACPI) -DPAD_DISPLAY_HANDOFF=$(PAD_DISPLAY_HANDOFF) -DPAD_NATIVE_DISPLAY=$(PAD_NATIVE_DISPLAY) -DPAD_LATE_NATIVE_DISPLAY=$(PAD_LATE_NATIVE_DISPLAY) -DPAD_DISPLAY_CLOCK_VOTE=$(PAD_DISPLAY_CLOCK_VOTE) -DPAD_TRACE_DISPLAY_CLOCK=$(PAD_TRACE_DISPLAY_CLOCK) -DPAD_SPLASH_RAIL_VOTE=$(PAD_SPLASH_RAIL_VOTE)
!endif

[PcdsFixedAtBuild]
  # Allocate the DXE log from reserved UEFI pages; no guessed physical address.
  gAdvLoggerPkgTokenSpaceGuid.PcdAdvancedLoggerPages|256
  gUniXNUPkgTokenSpaceGuid.PcdUniXNUDeviceModel|"tb520fu"
!if $(PAD_UFS_BOOT) == 1
  gUniXNUPkgTokenSpaceGuid.PcdUniXNUDebugLevel|0x00000002
!endif
  #
  # DDR Memory
  #
  gArmTokenSpaceGuid.PcdSystemMemoryBase|0x80000000

  #
  # UEFI Stack
  #
  gArmPlatformTokenSpaceGuid.PcdCPUCoresStackBase|0xA760D000
  gArmPlatformTokenSpaceGuid.PcdCPUCorePrimaryStackSize|0x40000

  #
  # SMBIOS
  #
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemManufacturer|"Lenovo"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemRetailModel|"Lenovo TB520FU"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemModel|"Lenovo TB520FU"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemRetailSku|"TB520FU"
  gSiliciumPkgTokenSpaceGuid.PcdSmbiosSystemBoardModel|"TB520FU"

  #
  # Simple Frame Buffer
  #
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferWidth|2944
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferHeight|1840
  gSiliciumPkgTokenSpaceGuid.PcdFrameBufferColorDepth|32

  #
  # Platform PEI
  #
  gQcomPkgTokenSpaceGuid.PcdPlatformType|"LA"

!if $(PAD_ACPI) == 1
  # AcpiPlatformDxe installs the tables of this FFS file (tb520fu.fdf): 64C6FC75-1B71-41F6-9711-66CE60EE8ED8
  gEfiMdeModulePkgTokenSpaceGuid.PcdAcpiTableStorageFile|{ 0x75, 0xFC, 0xC6, 0x64, 0x71, 0x1B, 0xF6, 0x41, 0x97, 0x11, 0x66, 0xCE, 0x60, 0xEE, 0x8E, 0xD8 }
!endif

[LibraryClasses]
  #
  # UniXNU
  #
  UniXNULib|UniXNUPkg/Library/UniXNULib/UniXNULib.inf
  FdtLib|MdePkg/Library/BaseFdtLib/BaseFdtLib.inf
  AdvancedLoggerAccessLib|AdvLoggerPkg/Library/AdvancedLoggerAccessLib/AdvancedLoggerAccessLib.inf
  AdvancedLoggerHdwPortLib|AdvLoggerPkg/Library/AdvancedLoggerHdwPortLibNull/AdvancedLoggerHdwPortLibNull.inf
  AssertLib|AdvLoggerPkg/Library/AssertLib/AssertLib.inf
  QrEncoderLib|MsGraphicsPkg/Library/QrEncoderLib/QrEncoderLib.inf

  #
  # Memory Libraries
  #
  MemoryMapLib|tb520fuPkg/Library/MemoryMapLib/MemoryMapLib.inf

  #
  # QCOM Libraries
  #
  ConfigurationMapLib|tb520fuPkg/Library/ConfigurationMapLib/ConfigurationMapLib.inf
!if $(PAD_RAMDISK_ONLY) == 1
  DeviceBootManagerLib|tb520fuPkg/Library/PadRamDiskBootManagerLib/PadRamDiskBootManagerLib.inf
!endif

[LibraryClasses.common.DXE_CORE]
  AdvancedLoggerLib|AdvLoggerPkg/Library/AdvancedLoggerLib/DxeCore/AdvancedLoggerLib.inf
  DebugLib|AdvLoggerPkg/Library/BaseDebugLibAdvancedLogger/BaseDebugLibAdvancedLogger.inf

[LibraryClasses.common.DXE_DRIVER, LibraryClasses.common.UEFI_DRIVER, LibraryClasses.common.UEFI_APPLICATION]
  AdvancedLoggerLib|AdvLoggerPkg/Library/AdvancedLoggerLib/Dxe/AdvancedLoggerLib.inf
  DebugLib|AdvLoggerPkg/Library/BaseDebugLibAdvancedLogger/BaseDebugLibAdvancedLogger.inf

[PcdsFeatureFlag]
  # Keep the collection in memory; never publish a locator through NVRAM.
  gAdvLoggerPkgTokenSpaceGuid.PcdAdvancedLoggerLocator|FALSE

[Components]
  #
  # UniXNU boot manager and the Darwin loader
  #
!if $(PAD_UFS_BOOT) == 0
  UniXNUPkg/Driver/UniXNURamDiskDxe/UniXNURamDiskDxe.inf
!endif
!if $(PAD_RAMDISK_ONLY) == 1
  tb520fuPkg/Drivers/PadInitrdDxe/PadInitrdDxe.inf
!endif
!if $(PAD_ACPI) == 1
  tb520fuPkg/Drivers/PadWinPeDiskDxe/PadWinPeDiskDxe.inf
!endif
!if $(PAD_WINDOWS_UFS) == 1
  tb520fuPkg/Drivers/PadUfsHandoffDxe/PadUfsHandoffDxe.inf
!endif
!if $(PAD_WINDOWS_WIFI) == 1
  tb520fuPkg/Drivers/PadWifiDxe/PadWifiDxe.inf
!endif
!if $(PAD_WINDOWS_ADSP) == 1
  tb520fuPkg/Drivers/PadAdspDxe/PadAdspDxe.inf {
    <BuildOptions>
      *_*_AARCH64_CC_FLAGS = -DPAD_WINDOWS_USB=$(PAD_WINDOWS_USB)
  }
!endif
  UniXNUPkg/Application/UniXNU/UniXNU.inf
  UniXNUPkg/Driver/UniXNUDxe/UniXNUDxe.inf
  UniXNUPkg/Driver/AdvancedLogDxe/AdvancedLogDxe.inf
!if $(PAD_PROBE_RESET) == 1
  tb520fuPkg/Drivers/PadProbeResetDxe/PadProbeResetDxe.inf {
    <BuildOptions>
      *_*_AARCH64_CC_FLAGS = -DPAD_PROBE_HARDWARE_WATCHDOG=$(PAD_PROBE_HARDWARE_WATCHDOG) -DPAD_PROBE_HANDOFF_WATCHDOG=$(PAD_PROBE_HANDOFF_WATCHDOG) -DPAD_PROBE_EXCEPTION_RESET=$(PAD_PROBE_EXCEPTION_RESET) -DPAD_PROBE_EXCEPTION_DELAY=$(PAD_PROBE_EXCEPTION_DELAY) -DPAD_PROBE_EXCEPTION_IMAGE=$(PAD_PROBE_EXCEPTION_IMAGE) -DPAD_PROBE_EXCEPTION_FV_INDEX=$(PAD_PROBE_EXCEPTION_FV_INDEX) -DPAD_PROBE_EXCEPTION_SPMI=$(PAD_PROBE_EXCEPTION_SPMI) -DPAD_CHARGER_ADSP=$(PAD_CHARGER_ADSP) -DPAD_PROBE_RAMDISK_STATE=$(PAD_PROBE_RAMDISK_STATE) -DPAD_PROBE_UFS_READ=$(PAD_PROBE_UFS_READ) -DPAD_PROBE_UFS_EARLY=$(PAD_PROBE_UFS_EARLY) -DPAD_PROBE_UFS_GOP=$(PAD_PROBE_UFS_GOP) -DPAD_PROBE_UFS_FAT=$(PAD_PROBE_UFS_FAT) -DPAD_KEEP_FIRMWARE_DISPLAY=$(PAD_KEEP_FIRMWARE_DISPLAY) -DPAD_PANEL_ALPHA_PATTERN=$(PAD_PANEL_ALPHA_PATTERN)
  }
!endif
!if $(PAD_PROBE_USB_LOG) == 1
  tb520fuPkg/Drivers/PadUsbLogDxe/PadUsbLogDxe.inf
!endif
!if $(PAD_STAGE_MARKS) == 1
  tb520fuPkg/Drivers/PadStageMarkDxe/PadStageMarkDxe.inf
!endif
!if $(PAD_PROTO_PROBE) == 1
  tb520fuPkg/Drivers/PadProtoProbeDxe/PadProtoProbeDxe.inf
!endif
!if $(PAD_KEYS) == 1
  tb520fuPkg/Drivers/Tb520fuKeyInputDxe/Tb520fuKeyInputDxe.inf
!endif
  DarwinBootPkg/Driver/DarwinBoot.inf {
    <BuildOptions>
      *_*_AARCH64_CC_FLAGS = -DPAD_PROBE_UFS_FAT=$(PAD_PROBE_UFS_FAT) -DPAD_PROBE_XNU_PAGES=$(PAD_PROBE_XNU_PAGES) -DPAD_PROBE_HANDOFF_WATCHDOG=$(PAD_PROBE_HANDOFF_WATCHDOG) -DPAD_KEEP_FIRMWARE_DISPLAY=$(PAD_KEEP_FIRMWARE_DISPLAY)
  }

  #
  # ACPI Tables
  #
  #tb520fu/AcpiTables.inf
