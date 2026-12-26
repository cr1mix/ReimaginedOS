@echo off
chcp 65001 >nul 2>&1
echo -- repair power plan (Intel CPU stuck at base clock)
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
if "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
:main
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Repair-Power-Plan.ps1"
if "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
