@echo off
chcp 65001 >nul 2>&1
mode con cols=100 lines=30 >nul 2>&1
echo ███╗   ██╗███████╗████████╗
echo ████╗  ██║██╔════╝╚══██╔══╝
echo ██╔██╗ ██║█████╗     ██║
echo ██║╚██╗██║██╔══╝     ██║
echo ██║ ╚████║███████╗   ██║
echo ╚═╝  ╚═══╝╚══════╝   ╚═╝
echo.
echo.
echo.
echo -- net revert (und-restore network stack to Windows defaults)
echo.
echo.
whoami /groups 2>nul 2>&1 | findstr /c:"S-1-16-12288" /c:"S-1-16-16384" >nul 2>&1 || (
    echo Administrator rights are required - relaunching as admin...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    if errorlevel 1 (echo Automatic relaunch failed - right-click the file and choose Run as administrator. & pause & exit /b 1)
    exit /b
)
echo Resetting network stack to Windows defaults...
netsh winsock reset >nul 2>&1
netsh int ip reset >nul 2>&1
netsh int tcp reset >nul 2>&1
netsh winsock reset catalog >nul 2>&1
ipconfig /flushdns >nul 2>&1
for /f %%k in ('reg query "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces" 2^>nul ^| findstr /r "{.*}"') do (reg delete "%%k" /v TcpAckFrequency /f >nul 2>&1 & reg delete "%%k" /v TCPNoDelay /f >nul 2>&1)
reg add "HKLM\SYSTEM\CurrentControlSet\Services\NetBT\Parameters" /v EnableLMHOSTS /t REG_DWORD /d 1 /f >nul 2>&1
echo Network stack reset - reboot recommended.
pause
exit /b 0
