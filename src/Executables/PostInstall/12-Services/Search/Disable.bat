@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ██████╗ ██╗███████╗ █████╗ ██████╗ ██╗     ███████╗
echo ██╔══██╗██║██╔════╝██╔══██╗██╔══██╗██║     ██╔════╝
echo ██║  ██║██║███████╗███████║██████╔╝██║     █████╗
echo ██║  ██║██║╚════██║██╔══██║██╔══██╗██║     ██╔══╝
echo ██████╔╝██║███████║██║  ██║██████╔╝███████╗███████╗
echo ╚═════╝ ╚═╝╚══════╝╚═╝  ╚═╝╚═════╝ ╚══════╝╚══════╝
echo.
echo -- search disable
echo.
echo.
echo.
echo.
echo.
whoami /groups 2>nul 2>&1 | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul 2>&1 || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
reg add "HKLM\SOFTWARE\Microsoft\PolicyManager\default\Search\DisableSearch" /v value /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v DisableSearch /t REG_DWORD /d 1 /f >nul 2>&1

echo Search disabled - reboot recommended.
pause

