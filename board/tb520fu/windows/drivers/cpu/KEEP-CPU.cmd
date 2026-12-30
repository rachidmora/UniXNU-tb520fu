@echo off
rem Only after TEST-CPU worked: load the driver at every start.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0install_pep.ps1' -StartType 1 *>&1 | Tee-Object -FilePath '%~dp0cpu-keep.txt'"
pause
