@echo off
rem Double-click. The screen may turn black: then see board/tb520fu/windows/drivers/gpu/README.md (undo from Linux).
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
  exit /b
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-vulkan.ps1"
pause
