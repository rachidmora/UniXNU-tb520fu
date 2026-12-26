@echo off
rem Double-click, after Wi-Fi works. Asks for administrator rights by itself. Result: brightness-result.txt here.
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "& '%~dp0bl\install_bl.ps1' *>&1 | Tee-Object -FilePath '%~dp0brightness-result.txt'"
pause
