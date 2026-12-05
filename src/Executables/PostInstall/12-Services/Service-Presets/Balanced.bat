@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ██████╗  █████╗ ██╗      █████╗ ███╗   ██╗ ██████╗███████╗██████╗
echo ██╔══██╗██╔══██╗██║     ██╔══██╗████╗  ██║██╔════╝██╔════╝██╔══██╗
echo ██████╔╝███████║██║     ███████║██╔██╗ ██║██║     █████╗  ██║  ██║
echo ██╔══██╗██╔══██║██║     ██╔══██║██║╚██╗██║██║     ██╔══╝  ██║  ██║
echo ██████╔╝██║  ██║███████╗██║  ██║██║ ╚████║╚██████╗███████╗██████╔╝
echo ╚═════╝ ╚═╝  ╚═╝╚══════╝╚═╝  ╚═╝╚═╝  ╚═══╝ ╚═════╝╚══════╝╚═════╝
echo.
echo -- balanced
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
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Service-Preset-Restore.ps1" -Tier Balanced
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
sc.exe stop AJRouter >nul 2>&1
sc.exe config AJRouter start= disabled >nul 2>&1
sc.exe stop CertPropSvc >nul 2>&1
sc.exe config CertPropSvc start= disabled >nul 2>&1
sc.exe stop Browser >nul 2>&1
sc.exe config Browser start= disabled >nul 2>&1
sc.exe stop TrkWks >nul 2>&1
sc.exe config TrkWks start= disabled >nul 2>&1
sc.exe stop lfsvc >nul 2>&1
sc.exe config lfsvc start= disabled >nul 2>&1
sc.exe stop Mcx2Svc >nul 2>&1
sc.exe config Mcx2Svc start= disabled >nul 2>&1
sc.exe stop CscService >nul 2>&1
sc.exe config CscService start= disabled >nul 2>&1
sc.exe stop WpcMonSvc >nul 2>&1
sc.exe config WpcMonSvc start= disabled >nul 2>&1
sc.exe stop PNRPsvc >nul 2>&1
sc.exe config PNRPsvc start= disabled >nul 2>&1
sc.exe stop RemoteRegistry >nul 2>&1
sc.exe config RemoteRegistry start= disabled >nul 2>&1
sc.exe stop RemoteAccess >nul 2>&1
sc.exe config RemoteAccess start= disabled >nul 2>&1
sc.exe stop TapiSrv >nul 2>&1
sc.exe config TapiSrv start= disabled >nul 2>&1
sc.exe stop WMPNetworkSvc >nul 2>&1
sc.exe config WMPNetworkSvc start= disabled >nul 2>&1
sc.exe stop MessagingService >nul 2>&1
sc.exe config MessagingService start= disabled >nul 2>&1
sc.exe stop shpamsvc >nul 2>&1
sc.exe config shpamsvc start= disabled >nul 2>&1
sc.exe stop UCPD >nul 2>&1
sc.exe config UCPD start= disabled >nul 2>&1
sc.exe stop dam >nul 2>&1
sc.exe config dam start= disabled >nul 2>&1
sc.exe stop GpuEnergyDrv >nul 2>&1
sc.exe config GpuEnergyDrv start= disabled >nul 2>&1
sc.exe stop NetBT >nul 2>&1
sc.exe config NetBT start= disabled >nul 2>&1
sc.exe stop SysMain >nul 2>&1
sc.exe config SysMain start= disabled >nul 2>&1
sc.exe stop dps >nul 2>&1
sc.exe config dps start= disabled >nul 2>&1
sc.exe stop Ndu >nul 2>&1
sc.exe config Ndu start= disabled >nul 2>&1
sc.exe stop Beep >nul 2>&1
sc.exe config Beep start= disabled >nul 2>&1
sc.exe stop EntAppSvc >nul 2>&1
sc.exe config EntAppSvc start= disabled >nul 2>&1
sc.exe stop autotimesvc >nul 2>&1
sc.exe config autotimesvc start= disabled >nul 2>&1
sc.exe stop tzautoupdate >nul 2>&1
sc.exe config tzautoupdate start= disabled >nul 2>&1
sc.exe stop SSDPSRV >nul 2>&1
sc.exe config SSDPSRV start= disabled >nul 2>&1
sc.exe stop tcpipreg >nul 2>&1
sc.exe config tcpipreg start= disabled >nul 2>&1
sc.exe stop MSDTC >nul 2>&1
sc.exe config MSDTC start= disabled >nul 2>&1
sc.exe stop SmsRouter >nul 2>&1
sc.exe config SmsRouter start= disabled >nul 2>&1
sc.exe stop UserDataSvc >nul 2>&1
sc.exe config UserDataSvc start= disabled >nul 2>&1
sc.exe stop UnistoreSvc >nul 2>&1
sc.exe config UnistoreSvc start= disabled >nul 2>&1
sc.exe stop PimIndexMaintenanceSvc >nul 2>&1
sc.exe config PimIndexMaintenanceSvc start= disabled >nul 2>&1
sc.exe stop perceptionsimulation >nul 2>&1
sc.exe config perceptionsimulation start= disabled >nul 2>&1
sc.exe stop SpatialGraphFilter >nul 2>&1
sc.exe config SpatialGraphFilter start= disabled >nul 2>&1
sc.exe stop SharedRealitySvc >nul 2>&1
sc.exe config SharedRealitySvc start= disabled >nul 2>&1
sc.exe stop MixedRealityOpenXRSvc >nul 2>&1
sc.exe config MixedRealityOpenXRSvc start= disabled >nul 2>&1
sc.exe stop Wecsvc >nul 2>&1
sc.exe config Wecsvc start= disabled >nul 2>&1
sc.exe stop SEMgrSvc >nul 2>&1
sc.exe config SEMgrSvc start= disabled >nul 2>&1
sc.exe stop Fax >nul 2>&1
sc.exe config Fax start= disabled >nul 2>&1
sc.exe stop DialogBlockingService >nul 2>&1
sc.exe config DialogBlockingService start= disabled >nul 2>&1
sc.exe stop embeddedmode >nul 2>&1
sc.exe config embeddedmode start= disabled >nul 2>&1
sc.exe stop MsKeyboardFilter >nul 2>&1
sc.exe config MsKeyboardFilter start= disabled >nul 2>&1
sc.exe stop NetTcpPortSharing >nul 2>&1
sc.exe config NetTcpPortSharing start= disabled >nul 2>&1
sc.exe stop MSiSCSI >nul 2>&1
sc.exe config MSiSCSI start= disabled >nul 2>&1
sc.exe stop SCPolicySvc >nul 2>&1
sc.exe config SCPolicySvc start= disabled >nul 2>&1
sc.exe stop IpxlatCfgSvc >nul 2>&1
sc.exe config IpxlatCfgSvc start= disabled >nul 2>&1
sc.exe stop AxInstSV >nul 2>&1
sc.exe config AxInstSV start= disabled >nul 2>&1
sc.exe stop AppVClient >nul 2>&1
sc.exe config AppVClient start= disabled >nul 2>&1
sc.exe stop DcpSvc >nul 2>&1
sc.exe config DcpSvc start= disabled >nul 2>&1
sc.exe stop p2psvc >nul 2>&1
sc.exe config p2psvc start= disabled >nul 2>&1
sc.exe stop p2pimsvc >nul 2>&1
sc.exe config p2pimsvc start= disabled >nul 2>&1
sc.exe stop AppIDSvc >nul 2>&1
sc.exe config AppIDSvc start= disabled >nul 2>&1
sc.exe stop KtmRm >nul 2>&1
sc.exe config KtmRm start= disabled >nul 2>&1
sc.exe stop PeerDistSvc >nul 2>&1
sc.exe config PeerDistSvc start= disabled >nul 2>&1
sc.exe stop RasAcd >nul 2>&1
sc.exe config RasAcd start= disabled >nul 2>&1
sc.exe stop RasAuto >nul 2>&1
sc.exe config RasAuto start= disabled >nul 2>&1
sc.exe stop shpamsvc >nul 2>&1
sc.exe config shpamsvc start= disabled >nul 2>&1
sc.exe stop AssignedAccessManagerSvc >nul 2>&1
sc.exe config AssignedAccessManagerSvc start= disabled >nul 2>&1
sc.exe stop UmRdpService >nul 2>&1
sc.exe config UmRdpService start= disabled >nul 2>&1
sc.exe stop WarpJITSvc >nul 2>&1
sc.exe config WarpJITSvc start= disabled >nul 2>&1
sc.exe stop NvTelemetryContainer >nul 2>&1
sc.exe config NvTelemetryContainer start= disabled >nul 2>&1
sc.exe stop DSAService >nul 2>&1
sc.exe config DSAService start= disabled >nul 2>&1
sc.exe stop gupdate >nul 2>&1
sc.exe config gupdate start= disabled >nul 2>&1
sc.exe stop DsSvc >nul 2>&1
sc.exe config DsSvc start= disabled >nul 2>&1
sc.exe stop gupdatem >nul 2>&1
sc.exe config gupdatem start= disabled >nul 2>&1
sc.exe stop MozillaMaintenance >nul 2>&1
sc.exe config MozillaMaintenance start= disabled >nul 2>&1
sc.exe stop AdobeARMservice >nul 2>&1
sc.exe config AdobeARMservice start= disabled >nul 2>&1
echo.
echo BALANCED preset applied (85 services) - reboot recommended.
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "svc-tier" /t REG_SZ /d "balanced" /f >nul 2>&1
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "playbook-services" /t REG_SZ /d "balanced" /f >nul 2>&1
echo Finished - press Enter to exit.
if "%~1"=="/silent" exit /b 0
pause
