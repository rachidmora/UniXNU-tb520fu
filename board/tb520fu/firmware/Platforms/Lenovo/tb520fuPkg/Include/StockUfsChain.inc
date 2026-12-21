# Stock chain for UFS, in the ORIGINAL stock load order (EnvDxe and DALSYS first: HWIODxe asserts Not Found without them).
# PAD_UFS_CHAIN is a level 0..16: it loads the first N modules, so a crash or assert can be bisected.
# Included in the FV only, NOT in APRIORI: the DXE dispatcher then honours each module's depex.
# Deliberately no display, graphics, SPI/I2C, SDCC, PIL or Tz modules: those blanked the screen in the full set.
!if $(PAD_UFS_CHAIN) >= 1
  INF Binaries/tb520fu/QcomPkg/Drivers/EnvDxe/EnvDxeEnhanced.inf
!endif
!if $(PAD_UFS_CHAIN) >= 2
  INF Binaries/tb520fu/QcomPkg/Drivers/SmemDxe/SmemDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 3
  INF Binaries/tb520fu/QcomPkg/Drivers/DALSYSDxe/DALSYSDxe.inf
!endif
!if $(PAD_PROTO_PROBE) == 1
  INF tb520fuPkg/Drivers/PadProtoProbeDxe/PadProtoProbeDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 4
  INF Binaries/tb520fu/QcomPkg/Drivers/HWIODxe/HWIODxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 5
  INF Binaries/tb520fu/QcomPkg/Drivers/ChipInfoDxe/ChipInfoDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 6
  INF Binaries/tb520fu/QcomPkg/Drivers/PlatformInfoDxe/PlatformInfoDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 7
  INF Binaries/tb520fu/QcomPkg/Drivers/HALIOMMUDxe/HALIOMMUDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 8
  INF Binaries/tb520fu/QcomPkg/Drivers/ULogDxe/ULogDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 9
  INF Binaries/tb520fu/QcomPkg/Drivers/IPCCDxe/IPCCDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 10
  INF Binaries/tb520fu/QcomPkg/Drivers/CmdDbDxe/CmdDbDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 11
  INF Binaries/tb520fu/QcomPkg/Drivers/PwrUtilsDxe/PwrUtilsDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 12
  INF Binaries/tb520fu/QcomPkg/Drivers/NpaDxe/NpaDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 13
  INF Binaries/tb520fu/QcomPkg/Drivers/RpmhDxe/RpmhDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 14
  INF Binaries/tb520fu/QcomPkg/Drivers/VcsDxe/VcsDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 15
  INF Binaries/tb520fu/QcomPkg/Drivers/ClockDxe/ClockDxe.inf
!endif
!if $(PAD_UFS_CHAIN) >= 16
  INF Binaries/tb520fu/QcomPkg/Drivers/UFSDxe/UFSDxe.inf
!endif
