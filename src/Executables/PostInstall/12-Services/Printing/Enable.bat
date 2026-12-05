@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ███████╗███╗   ██╗ █████╗ ██████╗ ██╗     ███████╗
echo ██╔════╝████╗  ██║██╔══██╗██╔══██╗██║     ██╔════╝
echo █████╗  ██╔██╗ ██║███████║██████╔╝██║     █████╗
echo ██╔══╝  ██║╚██╗██║██╔══██║██╔══██╗██║     ██╔══╝
echo ███████╗██║ ╚████║██║  ██║██████╔╝███████╗███████╗
echo ╚══════╝╚═╝  ╚═══╝╚═╝  ╚═╝╚═════╝ ╚══════╝╚══════╝
echo.
echo -- printing enable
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
reg add "HKLM\SYSTEM\CurrentControlSet\Services\Spooler" /v Start /t REG_DWORD /d 2 /f >nul 2>&1
sc.exe config Spooler start= auto >nul 2>&1
for %%s in (PrintWorkFlowUserSvc StiSvc PrintNotify usbprint McpManagementService PrintScanBrokerService PrintDeviceConfigurationService) do (
    reg query "HKLM\SYSTEM\CurrentControlSet\Services\%%s" >nul 2>&1 && (
        reg add "HKLM\SYSTEM\CurrentControlSet\Services\%%s" /v Start /t REG_DWORD /d 3 /f >nul 2>&1
        sc.exe config %%s start= demand >nul 2>&1
    )
)
Dism /Online /Enable-Feature /FeatureName:Printing-Foundation-Features /NoRestart >nul 2>&1
Dism /Online /Enable-Feature /FeatureName:Printing-Foundation-InternetPrinting-Client /NoRestart >nul 2>&1
Dism /Online /Enable-Feature /FeatureName:Printing-PrintToPDFServices-Features /NoRestart >nul 2>&1
net start Spooler >nul 2>&1

echo Printing restored - reboot recommended.
pause

