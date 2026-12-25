# SPDX-License-Identifier: BSD-2-Clause-Patent
# UFS-capable UEFI (PAD_STORAGE=1), first step towards Windows. Load order taken from deinthoedoka/TB710FU-WOA @ 8fa14c3
# (tb710fuPkg APRIORI.inc), which reaches UFS on the same SoC. Module binaries are the TB520FU's own stock ones.
# This list is used for BOTH the APRIORI file and the FV: the earlier attempt left the chain to depex order.
# PmicDxe, VcsDxe, ICBDxe and RscDxe are left out here because that port reports aborts or resets with them.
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
  INF Binaries/tb520fu/QcomPkg/Drivers/ClockDxe/ClockDxe.inf
  # Directly after ClockDxe: it votes the display clocks on (mu-simplefb-display-clocks.patch).
  INF SiliciumPkg/Drivers/SimpleFbDxe/SimpleFbDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/ShmBridgeDxe/ShmBridgeDxeLA.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TzDxe/ScmDxeCompat.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/TLMMDxe/TLMMDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/I2CDxe/I2CDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/SPMIDxe/SPMIDxe.inf
  INF MdeModulePkg/Universal/ResetSystemRuntimeDxe/ResetSystemRuntimeDxe.inf
  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/DiskIoDxe/DiskIoDxe.inf
  INF Binaries/tb520fu/MdeModulePkg/Universal/Disk/PartitionDxe/PartitionDxe.inf
  INF MdeModulePkg/Universal/Disk/UnicodeCollation/EnglishDxe/EnglishDxe.inf
  INF Binaries/tb520fu/QcomPkg/Drivers/UFSDxe/UFSDxe.inf
  INF FatPkg/EnhancedFatDxe/Fat.inf
  INF MdeModulePkg/Universal/Variable/RuntimeDxe/VariableRuntimeDxe.inf
  INF MdeModulePkg/Universal/WatchdogTimerDxe/WatchdogTimer.inf
  INF MdeModulePkg/Universal/SecurityStubDxe/SecurityStubDxe.inf
  INF EmbeddedPkg/EmbeddedMonotonicCounter/EmbeddedMonotonicCounter.inf
  INF EmbeddedPkg/RealTimeClockRuntimeDxe/RealTimeClockRuntimeDxe.inf
  INF MdeModulePkg/Universal/PrintDxe/PrintDxe.inf
  INF MdeModulePkg/Universal/DevicePathDxe/DevicePathDxe.inf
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
