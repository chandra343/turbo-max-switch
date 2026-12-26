@echo off
rem Portable launcher: jalankan GUI tanpa instalasi (UAC akan muncul)
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
"%PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0TurboMax.ps1" %*
endlocal
