@echo off
rem Double-click to install only Bluetooth again. Asks for administrator rights by itself. Result: bt-result.txt here.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0install_bt.ps1' *>&1 | Tee-Object -FilePath '%~dp0bt-result.txt'"
pause
