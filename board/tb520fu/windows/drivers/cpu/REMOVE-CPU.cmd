@echo off
rem Removes the driver. Restart afterwards.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0install_pep.ps1' -Uninstall *>&1 | Tee-Object -FilePath '%~dp0cpu-remove.txt'"
pause
