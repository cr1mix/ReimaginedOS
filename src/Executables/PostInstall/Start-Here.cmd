@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
:menu
cls
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ███████╗████████╗ █████╗ ██████╗ ████████╗    ██╗  ██╗███████╗██████╗ ███████╗
echo ██╔════╝╚══██╔══╝██╔══██╗██╔══██╗╚══██╔══╝    ██║  ██║██╔════╝██╔══██╗██╔════╝
echo ███████╗   ██║   ███████║██████╔╝   ██║       ███████║█████╗  ██████╔╝█████╗
echo ╚════██║   ██║   ██╔══██║██╔══██╗   ██║       ██╔══██║██╔══╝  ██╔══██╗██╔══╝
echo ███████║   ██║   ██║  ██║██║  ██║   ██║       ██║  ██║███████╗██║  ██║███████╗
echo ╚══════╝   ╚═╝   ╚═╝  ╚═╝╚═╝  ╚═╝   ╚═╝       ╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚══════╝
echo.
echo.ReimaginedOS by cr1mix - discord.gg/NjkgT7vXBb
echo.
echo.
echo Pick a section to open (each folder explains its scripts):
echo.
echo [1] CPU           [2] GPU            [3] Gaming         [4] Network
echo [5] Taskbar       [6] Explorer       [7] Windows        [8] Privacy
echo [9] Telemetry     [0] System         [A] Updates        [B] Services
echo [C] Security      [D] Power          [E] Storage        [F] Apps
echo [G] Guides
echo.
echo [Q] Quit
echo.
echo.
choice /C 1234567890ABCDEFGQ /N /M "Choice: "
if errorlevel 18 exit /b 0
if errorlevel 17 start "" "%~dp0Guides" & goto :again
if errorlevel 16 start "" "%~dp0\16-Apps" & goto :again
if errorlevel 15 start "" "%~dp0\15-Storage" & goto :again
if errorlevel 14 start "" "%~dp0\14-Power" & goto :again
if errorlevel 13 start "" "%~dp0\13-Security" & goto :again
if errorlevel 12 start "" "%~dp0\12-Services" & goto :again
if errorlevel 11 start "" "%~dp0\11-Updates" & goto :again
if errorlevel 10 start "" "%~dp0\10-System" & goto :again
if errorlevel 9 start "" "%~dp0\9-Telemetry" & goto :again
if errorlevel 8 start "" "%~dp0\8-Privacy" & goto :again
if errorlevel 7 start "" "%~dp0\7-Windows" & goto :again
if errorlevel 6 start "" "%~dp0\6-Explorer" & goto :again
if errorlevel 5 start "" "%~dp0\5-Taskbar" & goto :again
if errorlevel 4 start "" "%~dp0\4-Network" & goto :again
if errorlevel 3 start "" "%~dp0\3-Gaming" & goto :again
if errorlevel 2 start "" "%~dp0\2-GPU" & goto :again
start "" "%~dp0\1-CPU"
goto :again
:again
echo.
echo Back to menu: press Enter.
pause >nul
goto :menu

