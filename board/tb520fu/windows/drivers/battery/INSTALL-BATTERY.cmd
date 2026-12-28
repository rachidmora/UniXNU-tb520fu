@echo off
rem Double-click, only after the ADSP start was seen on screen. Result: battery-result.txt here.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0install_batt.ps1' *>&1 | Tee-Object -FilePath '%~dp0battery-result.txt'"
pause
