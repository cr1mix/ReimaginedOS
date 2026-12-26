@echo off
if /i "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
:main
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Remove-App.ps1" -Families Microsoft.WindowsCalculator
if /i "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
exit /b %errorlevel%
