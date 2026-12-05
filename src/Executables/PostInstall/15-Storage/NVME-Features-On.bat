@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ███╗   ██╗██╗   ██╗███╗   ███╗███████╗
echo ████╗  ██║██║   ██║████╗ ████║██╔════╝
echo ██╔██╗ ██║██║   ██║██╔████╔██║█████╗
echo ██║╚██╗██║╚██╗ ██╔╝██║╚██╔╝██║██╔══╝
echo ██║ ╚████║ ╚████╔╝ ██║ ╚═╝ ██║███████╗
echo ╚═╝  ╚═══╝  ╚═══╝  ╚═╝     ╚═╝╚══════╝
echo.
echo.
echo.
echo.
echo.
echo -- nvme features on
setlocal
echo.
echo.
echo.
echo.
echo.
echo.
echo.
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
if not exist "%SystemDrive%\ReimaginedOS-ServiceBackup" mkdir "%SystemDrive%\ReimaginedOS-ServiceBackup" >nul 2>&1
reg export "HKLM\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides" "%SystemDrive%\ReimaginedOS-ServiceBackup\feature-overrides-backup.reg" /y >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides" /v "735209102" /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides" /v "1853569164" /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides" /v "156965516" /t REG_DWORD /d 1 /f >nul 2>&1
reg add "HKLM\SYSTEM\CurrentControlSet\Policies\Microsoft\FeatureManagement\Overrides" /v "1409234060" /t REG_DWORD /d 1 /f >nul 2>&1
echo Native NVMe features on - reboot required.
echo.
echo Finished - press Enter to exit.
pause

