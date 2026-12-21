# SPDX-License-Identifier: BSD-2-Clause-Patent
# OPD2404 RAM disk boot uses the stock splash, shared FAT and UniXNU loader.
  INF MdeModulePkg/Core/Dxe/DxeMain.inf
  INF MdeModulePkg/Universal/PCD/Dxe/Pcd.inf
  INF MdeModulePkg/Universal/ReportStatusCodeRouter/RuntimeDxe/ReportStatusCodeRouterRuntimeDxe.inf
  INF MdeModulePkg/Universal/StatusCodeHandler/RuntimeDxe/StatusCodeHandlerRuntimeDxe.inf
  INF MdeModulePkg/Core/RuntimeDxe/RuntimeDxe.inf
  INF ArmPkg/Drivers/CpuDxe/CpuDxe.inf
  INF ArmPkg/Drivers/ArmGicDxe/ArmGicDxe.inf
  INF EmbeddedPkg/MetronomeDxe/MetronomeDxe.inf
  INF ArmPkg/Drivers/TimerDxe/TimerDxe.inf
!if $(PAD_PROBE_RESET) == 1
  INF tb520fuPkg/Drivers/PadProbeResetDxe/PadProbeResetDxe.inf
!endif
  INF MdeModulePkg/Universal/ResetSystemRuntimeDxe/ResetSystemRuntimeDxe.inf
  INF SiliciumPkg/Drivers/SimpleFbDxe/SimpleFbDxe.inf
!if $(PAD_STAGE_MARKS) == 1
  INF tb520fuPkg/Drivers/PadStageMarkDxe/PadStageMarkDxe.inf
!endif
  INF MdeModulePkg/Universal/DevicePathDxe/DevicePathDxe.inf
  INF MdeModulePkg/Universal/Disk/DiskIoDxe/DiskIoDxe.inf
  INF MdeModulePkg/Universal/Disk/PartitionDxe/PartitionDxe.inf
  INF MdeModulePkg/Universal/Disk/UnicodeCollation/EnglishDxe/EnglishDxe.inf
  INF FatPkg/EnhancedFatDxe/Fat.inf
  INF MdeModulePkg/Universal/Variable/RuntimeDxe/VariableRuntimeDxe.inf
  INF MdeModulePkg/Universal/WatchdogTimerDxe/WatchdogTimer.inf
  INF MdeModulePkg/Universal/SecurityStubDxe/SecurityStubDxe.inf
  INF EmbeddedPkg/EmbeddedMonotonicCounter/EmbeddedMonotonicCounter.inf
  INF EmbeddedPkg/RealTimeClockRuntimeDxe/RealTimeClockRuntimeDxe.inf
  INF MdeModulePkg/Universal/PrintDxe/PrintDxe.inf
  INF MdeModulePkg/Universal/CapsuleRuntimeDxe/CapsuleRuntimeDxe.inf
  INF MdeModulePkg/Universal/HiiDatabaseDxe/HiiDatabaseDxe.inf
!if $(PAD_KEYS) == 1
  INF tb520fuPkg/Drivers/Tb520fuKeyInputDxe/Tb520fuKeyInputDxe.inf
!endif
  INF MdeModulePkg/Universal/BdsDxe/BdsDxe.inf
  INF EmbeddedPkg/SimpleTextInOutSerial/SimpleTextInOutSerial.inf
  INF MdeModulePkg/Universal/Console/ConPlatformDxe/ConPlatformDxe.inf
  INF MdeModulePkg/Universal/Console/ConSplitterDxe/ConSplitterDxe.inf
  INF MdeModulePkg/Universal/Console/GraphicsConsoleDxe/GraphicsConsoleDxe.inf
# Minimal stock chain that lets UFSDxe publish the UFS block devices (same list as the TB710FU port).
# PAD_UFS_CHAIN is a level 0..8: it loads the first N modules, so a crash can be bisected.
# Deliberately no display, graphics, DAL, SPI/I2C, SDCC, PIL or Tz modules: those blanked the screen.
!if $(PAD_UFS_CHAIN) >= 1
  INF Binaries/tb520fu/QcomPkg/Drivers/SmemDxe/SmemDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 2
  INF Binaries/tb520fu/QcomPkg/Drivers/HWIODxe/HWIODxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 3
  INF Binaries/tb520fu/QcomPkg/Drivers/CmdDbDxe/CmdDbDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 4
  INF Binaries/tb520fu/QcomPkg/Drivers/PwrUtilsDxe/PwrUtilsDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 5
  INF Binaries/tb520fu/QcomPkg/Drivers/NpaDxe/NpaDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 6
  INF Binaries/tb520fu/QcomPkg/Drivers/RpmhDxe/RpmhDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 7
  INF Binaries/tb520fu/QcomPkg/Drivers/ClockDxe/ClockDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 8
  INF Binaries/tb520fu/QcomPkg/Drivers/UFSDxe/UFSDxe.inf
!endif
