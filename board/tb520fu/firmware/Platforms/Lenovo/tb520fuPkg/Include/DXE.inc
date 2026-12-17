  INF MdeModulePkg/Core/Dxe/DxeMain.inf
  INF MdeModulePkg/Universal/PCD/Dxe/Pcd.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/EnvDxe/EnvDxeEnhanced.inf

  INF MdeModulePkg/Universal/ReportStatusCodeRouter/RuntimeDxe/ReportStatusCodeRouterRuntimeDxe.inf
  INF MdeModulePkg/Universal/StatusCodeHandler/RuntimeDxe/StatusCodeHandlerRuntimeDxe.inf
  INF ArmPkg/Drivers/CpuDxe/CpuDxe.inf
  INF MdeModulePkg/Core/RuntimeDxe/RuntimeDxe.inf
  INF MdeModulePkg/Universal/SecurityStubDxe/SecurityStubDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/ShmBridgeDxe/ShmBridgeDxeLA.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TzDxe/ScmDxeCompat.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TzDxe/TzDxeLA.inf

  INF MdeModulePkg/Universal/WatchdogTimerDxe/WatchdogTimer.inf
  INF MdeModulePkg/Universal/CapsuleRuntimeDxe/CapsuleRuntimeDxe.inf
  INF MdeModulePkg/Universal/Variable/RuntimeDxe/VariableRuntimeDxe.inf
  INF EmbeddedPkg/EmbeddedMonotonicCounter/EmbeddedMonotonicCounter.inf
  INF MdeModulePkg/Universal/ResetSystemRuntimeDxe/ResetSystemRuntimeDxe.inf
  INF EmbeddedPkg/RealTimeClockRuntimeDxe/RealTimeClockRuntimeDxe.inf
  INF EmbeddedPkg/MetronomeDxe/MetronomeDxe.inf
  INF MdeModulePkg/Universal/HiiDatabaseDxe/HiiDatabaseDxe.inf
  INF ArmPkg/Drivers/ArmGicDxe/ArmGicDxe.inf
  INF ArmPkg/Drivers/TimerDxe/TimerDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/ChipInfoDxe/ChipInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PlatformInfoDxe/PlatformInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/DALSYSDxe/DALSYSDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/HALIOMMUDxe/HALIOMMUDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/HWIODxe/HWIODxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TLMMDxe/TLMMDxe.inf
!if $(PAD_UFS_BOOT) == 0 || $(PAD_NATIVE_DISPLAY) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/PmicDxe/PmicDxeLa.inf
!endif

  INF MdeModulePkg/Universal/DevicePathDxe/DevicePathDxe.inf

  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/DiskIoDxe/DiskIoDxe.inf
  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/PartitionDxe/PartitionDxe.inf

  INF FatPkg/EnhancedFatDxe/Fat.inf
  INF MdeModulePkg/Universal/Disk/UnicodeCollation/EnglishDxe/EnglishDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/UFSDxe/UFSDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/CmdDbDxe/CmdDbDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PwrUtilsDxe/PwrUtilsDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/RpmhDxe/RpmhDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/NpaDxe/NpaDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ULogDxe/ULogDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/VcsDxe/VcsDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ClockDxe/ClockDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SPMIDxe/SPMIDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ICBDxe/ICBDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SmemDxe/SmemDxe.inf

  INF MdeModulePkg/Universal/BdsDxe/BdsDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/RscDxe/RscDxe.inf

  INF EmbeddedPkg/SimpleTextInOutSerial/SimpleTextInOutSerial.inf
  INF MdeModulePkg/Universal/PrintDxe/PrintDxe.inf
  INF MdeModulePkg/Universal/Console/ConPlatformDxe/ConPlatformDxe.inf
  INF MdeModulePkg/Universal/Console/ConSplitterDxe/ConSplitterDxe.inf
  INF MdeModulePkg/Universal/Console/GraphicsConsoleDxe/GraphicsConsoleDxe.inf

!if $(USE_CUSTOM_DISPLAY_DRIVER) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/CPRDxe/CPRDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/GpiDxe/GpiDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SPIDxe/SPIDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/I2CDxe/I2CDxe.inf
!if $(PAD_UFS_BOOT) == 0
  INF Binaries/tb520fu/QcomPkg/Drivers/SdccDxe/SdccDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/FeatureEnablerDxe/FeatureEnablerDxe.inf

!if $(USE_CUSTOM_DISPLAY_DRIVER) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/DisplayDxe/DisplayDxe.inf
!if $(PAD_UFS_BOOT) == 0
  # Re-enable (power-cycle) the panel after DXE display resets.
  # Same pattern used by enchilada / miatoll / equuleus / lavender.
  INF QcomPkg/Drivers/DisplayReEnablerDxe/DisplayReEnablerDxe.inf
!endif
!else
  INF SiliciumPkg/Drivers/SimpleFbDxe/SimpleFbDxe.inf
!endif

  INF Binaries/tb520fu/QcomPkg/Drivers/ButtonsDxe/ButtonsDxe.inf
!if $(PAD_UFS_BOOT) == 0
  INF Binaries/tb520fu/QcomPkg/Drivers/ChargerExDxe/ChargerExDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/IPCCDxe/IPCCDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/Smp2pDxe/Smp2pDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SSRDxe/SSRDxe.inf
  # Crashes
  # INF Binaries/tb520fu/QcomPkg/Drivers/GLinkDxe/GLinkDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/OcdtDxe/OplusProject.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PmicGlinkDxe/PmicGlinkDxe.inf
!if $(PAD_UFS_BOOT) == 0
  INF Binaries/tb520fu/QcomPkg/Drivers/QcomChargerDxe/QcomChargerDxeLA.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbPwrCtrlDxe/UsbPwrCtrlDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TsensDxe/TsensDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/LimitsDxe/LimitsDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/DDRInfoDxe/DDRInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbfnDwc3Dxe/UsbfnDwc3Dxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/XhciPciEmulationDxe/XhciPciEmulationDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/XhciDxe/XhciDxe.inf

  INF MdeModulePkg/Bus/Usb/UsbBusDxe/UsbBusDxe.inf
  INF MdeModulePkg/Bus/Usb/UsbKbDxe/UsbKbDxe.inf
  INF MdeModulePkg/Bus/Usb/UsbMassStorageDxe/UsbMassStorageDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/UsbMsdDxe/UsbMsdDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbDeviceDxe/UsbDeviceDxe.inf
!if $(PAD_UFS_BOOT) == 0
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbConfigDxe/UsbConfigDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbInitDxe/UsbInitDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/UCDxe/UCDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/RNGDxe/RngDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PILDxe/PILDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PILProxyDxe/PILProxyDxe.inf
