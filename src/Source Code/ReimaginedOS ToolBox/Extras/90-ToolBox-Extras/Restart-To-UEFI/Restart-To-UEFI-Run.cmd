@echo off
shutdown.exe /r /fw /t 15 /c "ReimaginedOS ToolBox: restarting into UEFI setup (Secure Boot / TPM). Run 'shutdown /a' to cancel."
if errorlevel 1 (echo This PC does not support restarting into firmware setup from Windows - use the BIOS key at boot. & exit /b 1)
exit /b 0
