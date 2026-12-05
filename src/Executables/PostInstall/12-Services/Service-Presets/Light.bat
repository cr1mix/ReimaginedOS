@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ██╗     ██╗ ██████╗ ██╗  ██╗████████╗
echo ██║     ██║██╔════╝ ██║  ██║╚══██╔══╝
echo ██║     ██║██║  ███╗███████║   ██║
echo ██║     ██║██║   ██║██╔══██║   ██║
echo ███████╗██║╚██████╔╝██║  ██║   ██║
echo ╚══════╝╚═╝ ╚═════╝ ╚═╝  ╚═╝   ╚═╝
echo.
echo -- light
setlocal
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
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Service-Preset-Restore.ps1" -Tier Light
sc.exe stop DiagTrack >nul 2>&1
sc.exe config DiagTrack start= disabled >nul 2>&1
sc.exe stop dmwappushservice >nul 2>&1
sc.exe config dmwappushservice start= disabled >nul 2>&1
sc.exe stop diagnosticshub.standardcollector.service >nul 2>&1
sc.exe config diagnosticshub.standardcollector.service start= disabled >nul 2>&1
sc.exe stop RetailDemo >nul 2>&1
sc.exe config RetailDemo start= disabled >nul 2>&1
sc.exe stop WdiSystemHost >nul 2>&1
sc.exe config WdiSystemHost start= disabled >nul 2>&1
sc.exe stop WdiServiceHost >nul 2>&1
sc.exe config WdiServiceHost start= disabled >nul 2>&1
sc.exe stop troubleshootingsvc >nul 2>&1
sc.exe config troubleshootingsvc start= disabled >nul 2>&1
sc.exe stop diagsvc >nul 2>&1
sc.exe config diagsvc start= disabled >nul 2>&1
sc.exe stop InventorySvc >nul 2>&1
sc.exe config InventorySvc start= disabled >nul 2>&1
sc.exe stop wisvc >nul 2>&1
sc.exe config wisvc start= disabled >nul 2>&1
sc.exe stop pcasvc >nul 2>&1
sc.exe config pcasvc start= disabled >nul 2>&1
sc.exe stop dusmsvc >nul 2>&1
sc.exe config dusmsvc start= disabled >nul 2>&1
sc.exe stop WSAIFabricSvc >nul 2>&1
sc.exe config WSAIFabricSvc start= disabled >nul 2>&1
sc.exe stop svsvc >nul 2>&1
sc.exe config svsvc start= disabled >nul 2>&1
sc.exe stop wercplsupport >nul 2>&1
sc.exe config wercplsupport start= disabled >nul 2>&1
sc.exe stop WerSvc >nul 2>&1
sc.exe config WerSvc start= disabled >nul 2>&1
echo.
echo LIGHT preset applied (16 services) - reboot recommended.
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "svc-tier" /t REG_SZ /d "light" /f >nul 2>&1
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "playbook-services" /t REG_SZ /d "light" /f >nul 2>&1
echo Finished - press Enter to exit.
if "%~1"=="/silent" exit /b 0
pause
