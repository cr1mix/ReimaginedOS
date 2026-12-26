@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Restore-Default-Services.ps1"
exit /b %errorlevel%
