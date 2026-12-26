@echo off
chcp 65001 >nul 2>&1
echo ██████╗ ███████╗██████╗ ██╗      ██████╗ ██╗   ██╗    ████████╗ ██████╗  ██████╗ ██╗     ██████╗  ██████╗ ██╗  ██╗
echo ██╔══██╗██╔════╝██╔══██╗██║     ██╔═══██╗╚██╗ ██╔╝    ╚══██╔══╝██╔═══██╗██╔═══██╗██║     ██╔══██╗██╔═══██╗╚██╗██╔╝
echo ██║  ██║█████╗  ██████╔╝██║     ██║   ██║ ╚████╔╝        ██║   ██║   ██║██║   ██║██║     ██████╔╝██║   ██║ ╚███╔╝
echo ██║  ██║██╔══╝  ██╔═══╝ ██║     ██║   ██║  ╚██╔╝         ██║   ██║   ██║██║   ██║██║     ██╔══██╗██║   ██║ ██╔██╗
echo ██████╔╝███████╗██║     ███████╗╚██████╔╝   ██║          ██║   ╚██████╔╝╚██████╔╝███████╗██████╔╝╚██████╔╝██╔╝ ██╗
echo ╚═════╝ ╚══════╝╚═╝     ╚══════╝ ╚═════╝    ╚═╝          ╚═╝    ╚═════╝  ╚═════╝ ╚══════╝╚═════╝  ╚═════╝ ╚═╝  ╚═╝
echo.
mode con cols=100 lines=30 >nul 2>&1
echo.
echo.
echo.
echo.
echo.
echo.
echo.
echo.
setlocal enabledelayedexpansion
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -WindowStyle Hidden -Command "Start-Process '%~f0' -ArgumentList '%*' -Verb RunAs" 2>nul || (echo Run this file as Administrator. & pause & exit /b 1)
    exit /b
)
set "DEST=%SystemDrive%\Program Files\ReimaginedOS ToolBox"
set "LOG=NUL"
set "SRC=%~dp0..\ReimaginedOS ToolBox"
echo [%date% %time%] deploy-toolbox.bat START >> "%LOG%" 2>nul
echo [%date% %time%] SRC=%SRC% >> "%LOG%" 2>nul
echo [%date% %time%] DEST=%DEST% >> "%LOG%" 2>nul

mkdir "%DEST%" >nul 2>&1

if exist "%SRC%\reimaginedos_toolbox.exe" (
    echo [%date% %time%] src exe FOUND >> "%LOG%" 2>nul
    rem mirror: files of an older ToolBox build are removed (settings and profiles are not stored here)
    robocopy "%SRC%" "%DEST%" /MIR /R:3 /W:2 /NP /NFL /NDL >> "%LOG%" 2>nul
    if errorlevel 8 xcopy "%SRC%\*" "%DEST%\" /E /I /Y /H /C /R >> "%LOG%" 2>nul
    goto :check
)

echo [%date% %time%] src exe NOT FOUND, fallback search (whole folder, never exe-only) >> "%LOG%" 2>nul
for /r "%~dp0.." %%F in (reimaginedos_toolbox.exe) do (
    if exist "%%F" if not exist "%DEST%\reimaginedos_toolbox.exe" (
        echo [%date% %time%] copy folder from %%~dpF >> "%LOG%" 2>nul
        xcopy "%%~dpF*" "%DEST%\" /E /I /Y /H /C /R >> "%LOG%" 2>nul
        if exist "%DEST%\reimaginedos_toolbox.exe" goto :check
    )
)

:check
set "EXE=%DEST%\reimaginedos_toolbox.exe"
if exist "%EXE%" (
    for %%F in ("%EXE%") do echo [%date% %time%] OK deployed %%F size=%%~zF >> "%LOG%" 2>nul
    if not exist "%DEST%\reimaginedos_toolbox.dll" (
        echo [%date% %time%] FAIL dll missing next to exe, dir listing: >> "%LOG%" 2>nul
        dir /b "%DEST%" >> "%LOG%" 2>nul
        exit /b 0
    )
    echo [%date% %time%] deploy verified, no GUI warmup on purpose (never launch UI as SYSTEM) >> "%LOG%" 2>nul
    exit /b 0
) else (
    echo [%date% %time%] FAIL exe NOT deployed, dir listing: >> "%LOG%" 2>nul
    dir /b "%DEST%" >> "%LOG%" 2>nul
    exit /b 0
)
