@echo off
rem First test: starts the driver now only. After a restart it is not loaded.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0install_pep.ps1' -StartType 3 -StartNow *>&1 | Tee-Object -FilePath '%~dp0cpu-test.txt'"
pause
