APRIORI DXE {
  INF MdeModulePkg/Core/Dxe/DxeMain.inf
  INF MdeModulePkg/Universal/PCD/Dxe/Pcd.inf
  INF QcomPkg/Drivers/IortDtDxe/IortDtDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/EnvDxe/EnvDxeEnhanced.inf

  INF MdeModulePkg/Universal/ReportStatusCodeRouter/RuntimeDxe/ReportStatusCodeRouterRuntimeDxe.inf
  INF MdeModulePkg/Universal/StatusCodeHandler/RuntimeDxe/StatusCodeHandlerRuntimeDxe.inf
  INF MdeModulePkg/Core/RuntimeDxe/RuntimeDxe.inf
  INF ArmPkg/Drivers/CpuDxe/CpuDxe.inf
  INF ArmPkg/Drivers/ArmGicDxe/ArmGicDxe.inf
  INF EmbeddedPkg/MetronomeDxe/MetronomeDxe.inf
  INF ArmPkg/Drivers/TimerDxe/TimerDxe.inf
!if $(PAD_PROBE_RESET) == 1 && $(PAD_PROBE_HARDWARE_WATCHDOG) == 0
  INF tb520fuPkg/Drivers/PadProbeResetDxe/PadProbeResetDxe.inf
!endif

  INF Binaries/tb520fu/QcomPkg/Drivers/SmemDxe/SmemDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/DALSYSDxe/DALSYSDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/HWIODxe/HWIODxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ChipInfoDxe/ChipInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PlatformInfoDxe/PlatformInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/HALIOMMUDxe/HALIOMMUDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ULogDxe/ULogDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/IPCCDxe/IPCCDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/Smp2pDxe/Smp2pDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SSRDxe/SSRDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/CmdDbDxe/CmdDbDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PwrUtilsDxe/PwrUtilsDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/NpaDxe/NpaDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/RpmhDxe/RpmhDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/VcsDxe/VcsDxe.inf
!if $(PAD_PROBE_RESET) == 1 && $(PAD_PROBE_HARDWARE_WATCHDOG) == 1 && ($(PAD_DISPLAY_HANDOFF) == 1 || $(PAD_SPLASH_RAIL_VOTE) == 1)
  INF tb520fuPkg/Drivers/PadProbeResetDxe/PadProbeResetDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/ClockDxe/ClockDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ICBDxe/ICBDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ShmBridgeDxe/ShmBridgeDxeLA.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TzDxe/ScmDxeCompat.inf
!if $(PAD_PROBE_RESET) == 1 && $(PAD_PROBE_HARDWARE_WATCHDOG) == 1 && $(PAD_DISPLAY_HANDOFF) == 0 && $(PAD_SPLASH_RAIL_VOTE) == 0
  INF tb520fuPkg/Drivers/PadProbeResetDxe/PadProbeResetDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/TLMMDxe/TLMMDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/I2CDxe/I2CDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SPMIDxe/SPMIDxe.inf

  INF MdeModulePkg/Universal/ResetSystemRuntimeDxe/ResetSystemRuntimeDxe.inf

!if $(PAD_UFS_BOOT) == 0 || $(PAD_NATIVE_DISPLAY) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/PmicDxe/PmicDxeLa.inf
!endif
  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/DiskIoDxe/DiskIoDxe.inf
  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/PartitionDxe/PartitionDxe.inf

  INF MdeModulePkg/Universal/Disk/UnicodeCollation/EnglishDxe/EnglishDxe.inf

!if $(PAD_UFS_BOOT) == 0
  INF Binaries/tb520fu/QcomPkg/Drivers/SdccDxe/SdccDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/UFSDxe/UFSDxe.inf

  INF FatPkg/EnhancedFatDxe/Fat.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/TzDxe/TzDxeLA.inf

  INF MdeModulePkg/Universal/Variable/RuntimeDxe/VariableRuntimeDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/DDRInfoDxe/DDRInfoDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/FeatureEnablerDxe/FeatureEnablerDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PILProxyDxe/PILProxyDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PILDxe/PILDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/GLinkDxe/GLinkDxe.inf

  INF MdeModulePkg/Universal/WatchdogTimerDxe/WatchdogTimer.inf
  INF MdeModulePkg/Universal/SecurityStubDxe/SecurityStubDxe.inf
  INF EmbeddedPkg/EmbeddedMonotonicCounter/EmbeddedMonotonicCounter.inf
  INF EmbeddedPkg/RealTimeClockRuntimeDxe/RealTimeClockRuntimeDxe.inf
  INF MdeModulePkg/Universal/PrintDxe/PrintDxe.inf
  INF MdeModulePkg/Universal/DevicePathDxe/DevicePathDxe.inf
  INF MdeModulePkg/Universal/CapsuleRuntimeDxe/CapsuleRuntimeDxe.inf
  INF MdeModulePkg/Universal/HiiDatabaseDxe/HiiDatabaseDxe.inf
  INF MdeModulePkg/Universal/BdsDxe/BdsDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/SPIDxe/SPIDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/PmicGlinkDxe/PmicGlinkDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbPwrCtrlDxe/UsbPwrCtrlDxe.inf
!if $(PAD_UFS_BOOT) == 0
  # The stock pre-OS charger touches an unavailable SPMI write channel
  # on the OPD2404 Fastboot handoff. Preserve the existing power state.
  INF Binaries/tb520fu/QcomPkg/Drivers/QcomChargerDxe/QcomChargerDxeLA.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ChargerExDxe/ChargerExDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbfnDwc3Dxe/UsbfnDwc3Dxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/XhciPciEmulationDxe/XhciPciEmulationDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/XhciDxe/XhciDxe.inf

  INF MdeModulePkg/Bus/Usb/UsbBusDxe/UsbBusDxe.inf
  INF MdeModulePkg/Bus/Usb/UsbKbDxe/UsbKbDxe.inf
  INF MdeModulePkg/Bus/Usb/UsbMassStorageDxe/UsbMassStorageDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/UsbMsdDxe/UsbMsdDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbDeviceDxe/UsbDeviceDxe.inf
!if $(PAD_UFS_BOOT) == 0
  # Firmware USB role selection depends on the pre-OS charger services.
  INF Binaries/tb520fu/QcomPkg/Drivers/UsbConfigDxe/UsbConfigDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/ButtonsDxe/ButtonsDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TsensDxe/TsensDxe.inf

!if $(USE_CUSTOM_DISPLAY_DRIVER) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/DisplayDxe/DisplayDxe.inf
!else
  INF SiliciumPkg/Drivers/SimpleFbDxe/SimpleFbDxe.inf
!endif
!if $(PAD_STAGE_MARKS) == 1
  INF tb520fuPkg/Drivers/PadStageMarkDxe/PadStageMarkDxe.inf
!endif

  INF Binaries/tb520fu/QcomPkg/Drivers/LimitsDxe/LimitsDxe.inf
!if $(USE_CUSTOM_DISPLAY_DRIVER) == 1
  INF Binaries/tb520fu/QcomPkg/Drivers/CPRDxe/CPRDxe.inf
!endif
  INF Binaries/tb520fu/QcomPkg/Drivers/GpiDxe/GpiDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UCDxe/UCDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/RNGDxe/RngDxe.inf

  INF EmbeddedPkg/SimpleTextInOutSerial/SimpleTextInOutSerial.inf
  INF MdeModulePkg/Universal/Console/ConPlatformDxe/ConPlatformDxe.inf
  INF MdeModulePkg/Universal/Console/ConSplitterDxe/ConSplitterDxe.inf
  INF MdeModulePkg/Universal/Console/GraphicsConsoleDxe/GraphicsConsoleDxe.inf

  INF Binaries/tb520fu/QcomPkg/Drivers/RscDxe/RscDxe.inf
}
