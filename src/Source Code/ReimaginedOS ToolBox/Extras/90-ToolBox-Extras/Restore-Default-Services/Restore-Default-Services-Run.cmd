@echo off
set "BK=%SystemDrive%\ReimaginedOS-ServiceBackup\windows-default-services.reg"
if not exist "%BK%" (echo No backup found at %BK% & exit /b 1)
reg.exe import "%BK%"
echo Windows default service start values re-imported - REBOOT now.
exit /b 0
