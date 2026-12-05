@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ███████╗██╗  ██╗████████╗██████╗ ███████╗███╗   ███╗███████╗
echo ██╔════╝╚██╗██╔╝╚══██╔══╝██╔══██╗██╔════╝████╗ ████║██╔════╝
echo █████╗   ╚███╔╝    ██║   ██████╔╝█████╗  ██╔████╔██║█████╗
echo ██╔══╝   ██╔██╗    ██║   ██╔══██╗██╔══╝  ██║╚██╔╝██║██╔══╝
echo ███████╗██╔╝ ██╗   ██║   ██║  ██║███████╗██║ ╚═╝ ██║███████╗
echo ╚══════╝╚═╝  ╚═╝   ╚═╝   ╚═╝  ╚═╝╚══════╝╚═╝     ╚═╝╚══════╝
echo.
echo -- extreme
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
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Service-Preset-Restore.ps1" -Tier Extreme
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
sc.exe stop SharedPC >nul 2>&1
sc.exe config SharedPC start= disabled >nul 2>&1
sc.exe stop UCPD >nul 2>&1
sc.exe config UCPD start= disabled >nul 2>&1
sc.exe stop dam >nul 2>&1
sc.exe config dam start= disabled >nul 2>&1
sc.exe stop GpuEnergyDrv >nul 2>&1
sc.exe config GpuEnergyDrv start= disabled >nul 2>&1
sc.exe stop NetBT >nul 2>&1
sc.exe config NetBT start= disabled >nul 2>&1
sc.exe stop NetBIOS >nul 2>&1
sc.exe config NetBIOS start= disabled >nul 2>&1
sc.exe stop Telemetry >nul 2>&1
sc.exe config Telemetry start= disabled >nul 2>&1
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
sc.exe stop SysMain >nul 2>&1
sc.exe config SysMain start= disabled >nul 2>&1
sc.exe stop ALG >nul 2>&1
sc.exe config ALG start= disabled >nul 2>&1
sc.exe stop SDRSVC >nul 2>&1
sc.exe config SDRSVC start= disabled >nul 2>&1
sc.exe stop QWAVE >nul 2>&1
sc.exe config QWAVE start= disabled >nul 2>&1
sc.exe stop PhoneSvc >nul 2>&1
sc.exe config PhoneSvc start= disabled >nul 2>&1
sc.exe stop autotimesvc >nul 2>&1
sc.exe config autotimesvc start= disabled >nul 2>&1
sc.exe stop tzautoupdate >nul 2>&1
sc.exe config tzautoupdate start= disabled >nul 2>&1
sc.exe stop dps >nul 2>&1
sc.exe config dps start= disabled >nul 2>&1
sc.exe stop Ndu >nul 2>&1
sc.exe config Ndu start= disabled >nul 2>&1
sc.exe stop Beep >nul 2>&1
sc.exe config Beep start= disabled >nul 2>&1
sc.exe stop EntAppSvc >nul 2>&1
sc.exe config EntAppSvc start= disabled >nul 2>&1
sc.exe stop cloudidsvc >nul 2>&1
sc.exe config cloudidsvc start= disabled >nul 2>&1
sc.exe stop CloudBackupRestoreSvc >nul 2>&1
sc.exe config CloudBackupRestoreSvc start= disabled >nul 2>&1
sc.exe stop fhsvc >nul 2>&1
sc.exe config fhsvc start= disabled >nul 2>&1
sc.exe stop wbengine >nul 2>&1
sc.exe config wbengine start= disabled >nul 2>&1
sc.exe stop WinRM >nul 2>&1
sc.exe config WinRM start= disabled >nul 2>&1
sc.exe stop SSDPSRV >nul 2>&1
sc.exe config SSDPSRV start= disabled >nul 2>&1
sc.exe stop WidgetUserService >nul 2>&1
sc.exe config WidgetUserService start= disabled >nul 2>&1
sc.exe stop GraphicsPerfSvc >nul 2>&1
sc.exe config GraphicsPerfSvc start= demand >nul 2>&1
sc.exe stop WebClient >nul 2>&1
sc.exe config WebClient start= disabled >nul 2>&1
sc.exe stop FDResPub >nul 2>&1
sc.exe config FDResPub start= disabled >nul 2>&1
sc.exe stop upnphost >nul 2>&1
sc.exe config upnphost start= disabled >nul 2>&1
sc.exe stop ADPSvc >nul 2>&1
sc.exe config ADPSvc start= disabled >nul 2>&1
sc.exe stop AppMgmt >nul 2>&1
sc.exe config AppMgmt start= disabled >nul 2>&1
sc.exe stop dcsvc >nul 2>&1
sc.exe config dcsvc start= disabled >nul 2>&1
sc.exe stop DmEnrollmentSvc >nul 2>&1
sc.exe config DmEnrollmentSvc start= disabled >nul 2>&1
sc.exe stop lltdsvc >nul 2>&1
sc.exe config lltdsvc start= disabled >nul 2>&1
sc.exe stop NaturalAuthentication >nul 2>&1
sc.exe config NaturalAuthentication start= disabled >nul 2>&1
sc.exe stop PerfHost >nul 2>&1
sc.exe config PerfHost start= disabled >nul 2>&1
sc.exe stop pla >nul 2>&1
sc.exe config pla start= disabled >nul 2>&1
sc.exe stop sstpsvc >nul 2>&1
sc.exe config sstpsvc start= disabled >nul 2>&1
sc.exe stop sgrmbroker >nul 2>&1
sc.exe config sgrmbroker start= disabled >nul 2>&1
sc.exe stop PNRPAutoReg >nul 2>&1
sc.exe config PNRPAutoReg start= disabled >nul 2>&1
sc.exe stop RpcLocator >nul 2>&1
sc.exe config RpcLocator start= disabled >nul 2>&1
sc.exe stop smphost >nul 2>&1
sc.exe config smphost start= disabled >nul 2>&1
sc.exe stop SNMPTrap >nul 2>&1
sc.exe config SNMPTrap start= disabled >nul 2>&1
sc.exe stop ssh-agent >nul 2>&1
sc.exe config ssh-agent start= disabled >nul 2>&1
sc.exe stop WiaRpc >nul 2>&1
sc.exe config WiaRpc start= disabled >nul 2>&1
sc.exe stop wcncsvc >nul 2>&1
sc.exe config wcncsvc start= disabled >nul 2>&1
sc.exe stop TieringEngineService >nul 2>&1
sc.exe config TieringEngineService start= disabled >nul 2>&1
sc.exe stop UevAgentService >nul 2>&1
sc.exe config UevAgentService start= disabled >nul 2>&1
sc.exe stop wmiApSrv >nul 2>&1
sc.exe config wmiApSrv start= demand >nul 2>&1
sc.exe stop workfolderssvc >nul 2>&1
sc.exe config workfolderssvc start= disabled >nul 2>&1
sc.exe stop scfilter >nul 2>&1
sc.exe config scfilter start= disabled >nul 2>&1
sc.exe stop RDPDR >nul 2>&1
sc.exe config RDPDR start= disabled >nul 2>&1
sc.exe stop RdpVideominiport >nul 2>&1
sc.exe config RdpVideominiport start= disabled >nul 2>&1
sc.exe stop terminpt >nul 2>&1
sc.exe config terminpt start= disabled >nul 2>&1
sc.exe stop TsUsbFlt >nul 2>&1
sc.exe config TsUsbFlt start= disabled >nul 2>&1
sc.exe stop TsUsbGD >nul 2>&1
sc.exe config TsUsbGD start= disabled >nul 2>&1
sc.exe stop tsusbhub >nul 2>&1
sc.exe config tsusbhub start= disabled >nul 2>&1
sc.exe stop bowser >nul 2>&1
sc.exe config bowser start= disabled >nul 2>&1
sc.exe stop lltdio >nul 2>&1
sc.exe config lltdio start= disabled >nul 2>&1
sc.exe stop rspndr >nul 2>&1
sc.exe config rspndr start= disabled >nul 2>&1
sc.exe stop MsLldp >nul 2>&1
sc.exe config MsLldp start= disabled >nul 2>&1
sc.exe stop NdisCap >nul 2>&1
sc.exe config NdisCap start= disabled >nul 2>&1
sc.exe stop Filetrace >nul 2>&1
sc.exe config Filetrace start= disabled >nul 2>&1
sc.exe stop VerifierExt >nul 2>&1
sc.exe config VerifierExt start= disabled >nul 2>&1
sc.exe stop buttonconverter >nul 2>&1
sc.exe config buttonconverter start= disabled >nul 2>&1
sc.exe stop circlass >nul 2>&1
sc.exe config circlass start= disabled >nul 2>&1
sc.exe stop CSC >nul 2>&1
sc.exe config CSC start= disabled >nul 2>&1
sc.exe stop amdfendr >nul 2>&1
sc.exe config amdfendr start= disabled >nul 2>&1
sc.exe stop amdfendrmgr >nul 2>&1
sc.exe config amdfendrmgr start= disabled >nul 2>&1
sc.exe stop wuqisvc >nul 2>&1
sc.exe config wuqisvc start= disabled >nul 2>&1
sc.exe stop LocalKdc >nul 2>&1
sc.exe config LocalKdc start= disabled >nul 2>&1
sc.exe stop refsdedupsvc >nul 2>&1
sc.exe config refsdedupsvc start= disabled >nul 2>&1
sc.exe stop hpatchmon >nul 2>&1
sc.exe config hpatchmon start= disabled >nul 2>&1
sc.exe stop McmSvc >nul 2>&1
sc.exe config McmSvc start= disabled >nul 2>&1
sc.exe stop WManSvc >nul 2>&1
sc.exe config WManSvc start= disabled >nul 2>&1
sc.exe stop MSRDC-Infrastructure >nul 2>&1
sc.exe config MSRDC-Infrastructure start= disabled >nul 2>&1
sc.exe stop midisrv >nul 2>&1
sc.exe config midisrv start= disabled >nul 2>&1
sc.exe stop lmhosts >nul 2>&1
sc.exe config lmhosts start= disabled >nul 2>&1
sc.exe stop serial >nul 2>&1
sc.exe config serial start= disabled >nul 2>&1
sc.exe stop serenum >nul 2>&1
sc.exe config serenum start= disabled >nul 2>&1
sc.exe stop sermouse >nul 2>&1
sc.exe config sermouse start= disabled >nul 2>&1
sc.exe stop fdc >nul 2>&1
sc.exe config fdc start= disabled >nul 2>&1
sc.exe stop flpydisk >nul 2>&1
sc.exe config flpydisk start= disabled >nul 2>&1
sc.exe stop sfloppy >nul 2>&1
sc.exe config sfloppy start= disabled >nul 2>&1
sc.exe stop LanmanServer >nul 2>&1
sc.exe config LanmanServer start= disabled >nul 2>&1
sc.exe stop hapticservice >nul 2>&1
sc.exe config hapticservice start= disabled >nul 2>&1
sc.exe stop jhi_service >nul 2>&1
sc.exe config jhi_service start= disabled >nul 2>&1
sc.exe stop lms >nul 2>&1
sc.exe config lms start= disabled >nul 2>&1
sc.exe stop rzactionsvc >nul 2>&1
sc.exe config rzactionsvc start= disabled >nul 2>&1
sc.exe stop lghubupdaterservice >nul 2>&1
sc.exe config lghubupdaterservice start= disabled >nul 2>&1
sc.exe stop logi_lamparray >nul 2>&1
sc.exe config logi_lamparray start= disabled >nul 2>&1
sc.exe stop cortexlauncherservice >nul 2>&1
sc.exe config cortexlauncherservice start= disabled >nul 2>&1
sc.exe stop dsaupdateservice >nul 2>&1
sc.exe config dsaupdateservice start= disabled >nul 2>&1
sc.exe stop appvvemgr >nul 2>&1
sc.exe config appvvemgr start= disabled >nul 2>&1
sc.exe stop hidir >nul 2>&1
sc.exe config hidir start= disabled >nul 2>&1
sc.exe stop usbcir >nul 2>&1
sc.exe config usbcir start= disabled >nul 2>&1
sc.exe stop rdpbus >nul 2>&1
sc.exe config rdpbus start= disabled >nul 2>&1
sc.exe stop synth3dvsc >nul 2>&1
sc.exe config synth3dvsc start= disabled >nul 2>&1
sc.exe stop aueplauncher >nul 2>&1
sc.exe config aueplauncher start= disabled >nul 2>&1
echo.
echo EXTREME preset applied (170 services) - reboot recommended.
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "svc-tier" /t REG_SZ /d "extreme" /f >nul 2>&1
reg add "HKLM\SOFTWARE\ReimaginedOS\State" /v "playbook-services" /t REG_SZ /d "extreme" /f >nul 2>&1
echo Finished - press Enter to exit.
if "%~1"=="/silent" exit /b 0
pause
