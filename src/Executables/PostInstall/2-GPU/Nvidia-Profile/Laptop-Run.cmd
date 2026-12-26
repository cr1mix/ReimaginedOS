@echo off
if /i "%~1"=="/silent" goto main
whoami /groups 2>nul | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul || (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)
:main
where nvidia-smi >nul 2>&1 || (echo No NVIDIA driver found - install the NVIDIA driver first. & exit /b 1)
"%~dp0nvidiaProfileInspector.exe" "%~dp0ReimaginedOS-Laptop.nip" -silent && echo ReimaginedOS laptop profile applied.
if /i "%~1"=="/silent" exit /b %errorlevel%
echo.
pause
exit /b %errorlevel%
