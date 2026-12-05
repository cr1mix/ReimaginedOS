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
echo.
echo -- defender delete
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
setlocal
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -ArgumentList '/silent' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
if "%~1"=="/silent" goto main
:main
if exist "C:\ReimaginedOS-ServiceBackup\defender-tamper-blocked.txt" (
    echo.
    echo The wizard could NOT stop Defender - Tamper Protection blocked it.
    echo Opening Defender settings: turn OFF Tamper Protection + Real-time protection,
    echo then come back here and press any key. Without that, delete cannot work.
    echo.
    start windowsdefender:
    pause
    del /f /q "C:\ReimaginedOS-ServiceBackup\defender-tamper-blocked.txt" 2>nul
    echo Retrying delete now that protections are off...
    echo.
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Defender-Delete.ps1"
if "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
exit /b %errorlevel%


