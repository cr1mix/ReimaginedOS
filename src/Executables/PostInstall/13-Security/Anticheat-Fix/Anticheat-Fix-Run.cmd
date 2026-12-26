@echo off
chcp 65001 >nul 2>&1
echo -- anticheat fix (restore boot + kernel protection)
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
if "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
:main
if "%~1"=="/silent" (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Anticheat-Fix.ps1" -Silent) else (powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Anticheat-Fix.ps1")
if "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
