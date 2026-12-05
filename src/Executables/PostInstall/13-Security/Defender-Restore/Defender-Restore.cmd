@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ██████╗ ███████╗███████╗███████╗███╗   ██╗██████╗ ███████╗██████╗
echo ██╔══██╗██╔════╝██╔════╝██╔════╝████╗  ██║██╔══██╗██╔════╝██╔══██╗
echo ██║  ██║█████╗  █████╗  █████╗  ██╔██╗ ██║██║  ██║█████╗  ██████╔╝
echo ██║  ██║██╔══╝  ██╔══╝  ██╔══╝  ██║╚██╗██║██║  ██║██╔══╝  ██╔══██╗
echo ██████╔╝███████╗██║     ███████╗██║ ╚████║██████╔╝███████╗██║  ██║
echo ╚═════╝ ╚══════╝╚═╝     ╚══════╝╚═╝  ╚═══╝╚═════╝ ╚══════╝╚═╝  ╚═╝
echo.
echo.
echo -- defender restore
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
rem ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix
rem Licensed under the GNU General Public License v3.0 or later - see LICENSE.txt
setlocal
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
:main
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Defender-Restore.ps1" -Mode On
echo.
pause
exit /b %errorlevel%

