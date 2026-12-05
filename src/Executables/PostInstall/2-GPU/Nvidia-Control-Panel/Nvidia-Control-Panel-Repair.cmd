@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo.
echo  NVIDIA Control Panel repair
echo  ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
echo.
echo -- re-enables the NVIDIA display containers and checks the panel
echo    is still installed. Reboot after it finishes.
echo.
setlocal
if "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
:main
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Nvidia-Control-Panel-Repair.ps1"
if "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
exit /b %errorlevel%
