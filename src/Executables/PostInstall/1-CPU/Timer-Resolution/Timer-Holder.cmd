@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ████████╗██╗███╗   ███╗███████╗██████╗
echo ╚══██╔══╝██║████╗ ████║██╔════╝██╔══██╗
echo    ██║   ██║██╔████╔██║█████╗  ██████╔╝
echo    ██║   ██║██║╚██╔╝██║██╔══╝  ██╔══██╗
echo    ██║   ██║██║ ╚═╝ ██║███████╗██║  ██║
echo    ╚═╝   ╚═╝╚═╝     ╚═╝╚══════╝╚═╝  ╚═╝
echo.
echo.
echo -- timer resolution session
echo ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
setlocal
if "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
set "TIMEREXE=%ProgramData%\ReimaginedOS\Timer\ReimaginedOSTimer.exe"
if not exist "%TIMEREXE%" set "TIMEREXE=%~dp0ReimaginedOSTimer.exe"
if not exist "%TIMEREXE%" (echo ReimaginedOSTimer.exe not found - run the playbook first. & pause & exit /b 1)
:menu
cls
echo R E I M A G I N E D O S   T I M E R   0 . 5 m s
echo by cr1mix  -  Windows
echo discord.gg/NjkgT7vXBb
echo.
echo Playbook default after boot: 1.0ms (CPU can idle).
echo This menu holds 0.5ms for lowest latency gaming.
echo.
echo [1] Only for this session (reboot goes back to 1.0ms)
echo [2] Always (every boot holds 0.5ms, more power draw)
echo [3] Only while this window stays open (close = release)
echo [0] Back to 1.0ms every boot (playbook default)
echo [X] Close (session holder keeps running if started)
echo.
set /p CH="  Choice: "
if /i "%CH%"=="1" goto session
if /i "%CH%"=="2" goto always
if /i "%CH%"=="3" goto hold
if /i "%CH%"=="0" goto restore
if /i "%CH%"=="X" exit /b 0
goto menu
:session
taskkill /f /im ReimaginedOSTimer.exe >nul 2>&1
start "" /min "%TIMEREXE%" --resolution 5000 --no-console
echo.
echo 0.5ms held for THIS SESSION only. Reboot restores 1.0ms.
echo.
pause
exit /b 0
:always
schtasks /change /tn "ReimaginedOS\TimerResolution" /tr "\"%TIMEREXE%\" --resolution 5000 --no-console" /f >nul 2>&1
if errorlevel 1 (
    schtasks /create /tn "ReimaginedOS\TimerResolution" /tr "\"%TIMEREXE%\" --resolution 5000 --no-console" /sc onlogon /ru SYSTEM /rl HIGHEST /f >nul 2>&1
)
taskkill /f /im ReimaginedOSTimer.exe >nul 2>&1
start "" /min "%TIMEREXE%" --resolution 5000 --no-console
echo.
echo 0.5ms set for EVERY boot. Pick 0 to go back to 1.0ms.
echo.
pause
exit /b 0
:restore
schtasks /change /tn "ReimaginedOS\TimerResolution" /tr "\"%TIMEREXE%\" --resolution 10000 --no-console" /f >nul 2>&1
taskkill /f /im ReimaginedOSTimer.exe >nul 2>&1
start "" /min "%TIMEREXE%" --resolution 10000 --no-console
echo.
echo Back to 1.0ms every boot (playbook default).
echo.
pause
exit /b 0
:hold
taskkill /f /im ReimaginedOSTimer.exe >nul 2>&1
echo.
echo Holding 0.5ms - CLOSE THIS WINDOW to release (1.0ms task still on boot).
echo.
"%TIMEREXE%" --resolution 5000
exit /b 0

