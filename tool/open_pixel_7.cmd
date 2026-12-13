@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0open_pixel_7.ps1"
if errorlevel 1 (
  pause
  exit /b 1
)
