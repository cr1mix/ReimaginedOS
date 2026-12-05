@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo  █████╗ ██████╗ ██████╗ ██╗  ██╗   ██╗
echo ██╔══██╗██╔══██╗██╔══██╗██║  ╚██╗ ██╔╝
echo ███████║██████╔╝██████╔╝██║   ╚████╔╝
echo ██╔══██║██╔═══╝ ██╔═══╝ ██║    ╚██╔╝
echo ██║  ██║██║     ██║     ███████╗██║
echo ╚═╝  ╚═╝╚═╝     ╚═╝     ╚══════╝╚═╝
echo.
echo.
echo.
echo.
echo.
echo -- apply optimized nvidia base profile (silent, automatic)
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
echo.
echo.
echo.
echo.
echo.
echo.
echo.
echo.
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
where nvidia-smi >nul 2>&1
if %errorlevel% neq 0 (
    echo No NVIDIA GPU here - nothing to do.
    pause
    exit /b 0
)
set NIP=ReimaginedOS.nip
set EDITION=Desktop
powershell -NoProfile -Command "$t=(Get-CimInstance Win32_SystemEnclosure).ChassisTypes; if ($t -contains 8 -or $t -contains 9 -or $t -contains 10 -or $t -contains 11 -or $t -contains 12 -or $t -contains 14 -or $t -contains 30 -or $t -contains 31 -or $t -contains 32) { exit 1 } else { exit 0 }" >nul 2>&1
if %errorlevel% equ 1 (
    set NIP=ReimaginedOS-Laptop.nip
    set EDITION=Laptop
)
echo Applying %EDITION% profile: %NIP%
"%~dp0nvidiaProfileInspector.exe" "%~dp0%NIP%" -silent
if %errorlevel% equ 0 (
    echo.
    echo NVIDIA %EDITION% profile applied - live, no reboot.
    pause
    exit /b 0
)
echo.
echo Silent import failed - import manually:
echo Open nvidiaProfileInspector.exe - File - Import Profile - %NIP% - Apply.
start "" "%~dp0nvidiaProfileInspector.exe"
pause


