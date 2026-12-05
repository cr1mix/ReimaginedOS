@echo off
chcp 65001 >nul 2>&1
echo  ██████╗ ███╗   ██╗███████╗██████╗ ██████╗ ██╗██╗   ██╗███████╗
echo ██╔═══██╗████╗  ██║██╔════╝██╔══██╗██╔══██╗██║██║   ██║██╔════╝
echo ██║   ██║██╔██╗ ██║█████╗  ██║  ██║██████╔╝██║██║   ██║█████╗
echo ██║   ██║██║╚██╗██║██╔══╝  ██║  ██║██╔══██╗██║╚██╗ ██╔╝██╔══╝
echo ╚██████╔╝██║ ╚████║███████╗██████╔╝██║  ██║██║ ╚████╔╝ ███████╗
echo  ╚═════╝ ╚═╝  ╚═══╝╚══════╝╚═════╝ ╚═╝  ╚═╝╚═╝  ╚═══╝  ╚══════╝
echo.
mode con cols=100 lines=30 >nul 2>&1
echo.
echo.
echo.
echo.
SETLOCAL EnableDelayedExpansion

taskkill /f /im OneDrive.exe > nul 2>&1
taskkill /f /im OneDrive.App.exe > nul 2>&1
taskkill /f /im FileCoAuth.exe > nul 2>&1

for %%k in (
    "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDrive"
    "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDrive"
    "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDrive"
) do (
    for /f "tokens=2,*" %%a in ('reg query %%k /v UninstallString 2^>nul ^| findstr /i "UninstallString"') do (
        call "%%b" > nul 2>&1
    )
)

for %%a in (
    "%windir%\System32\OneDriveSetup.exe"
    "%windir%\SysWOW64\OneDriveSetup.exe"
) do if exist "%%a" "%%a" /uninstall > nul 2>&1

for %%a in (
    "%windir%\System32\OneDriveSetup.exe"
    "%windir%\SysWOW64\OneDriveSetup.exe"
) do if exist "%%~a" (
    takeown /f "%%~a" /a > nul 2>&1
    icacls "%%~a" /grant administrators:F > nul 2>&1
    del /f /q "%%~a" > nul 2>&1
)
rmdir /q /s "%SystemDrive%\Users\Default\AppData\Local\Microsoft\OneDrive" > nul 2>&1
del /q /f "%SystemDrive%\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" > nul 2>&1
for /f "delims=" %%f in ('dir /b "%windir%\System32\Tasks\Microsoft\Windows\OneDrive" 2^>nul') do schtasks /delete /tn "\Microsoft\Windows\OneDrive\%%f" /f > nul 2>&1
rmdir /q /s "%windir%\System32\Tasks\Microsoft\Windows\OneDrive" > nul 2>&1
reg delete "HKU\.DEFAULT\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /f > nul 2>&1
rmdir /q /s "%LOCALAPPDATA%\Microsoft\OneDriveSetup" > nul 2>&1
rmdir /q /s "%SystemDrive%\Users\Default\AppData\Local\Microsoft\OneDriveSetup" > nul 2>&1
for /f "usebackq delims=" %%a in (`dir /b /a:d "%SystemDrive%\Users"`) do (
    rmdir /q /s "%SystemDrive%\Users\%%a\AppData\Local\Microsoft\OneDriveSetup" > nul 2>&1
    rmdir /q /s "%SystemDrive%\Users\%%a\AppData\Local\Microsoft\OneDrive\OneDriveTemp" > nul 2>&1
)

for %%r in (
    "%ProgramFiles%\Microsoft OneDrive"
    "%ProgramFiles(x86)%\Microsoft OneDrive"
    "%LOCALAPPDATA%\Microsoft\OneDrive"
) do if exist "%%~r" (
    for /f "delims=" %%f in ('dir /b /s "%%~r\OneDriveSetup.exe" 2^>nul') do "%%f" /uninstall > nul 2>&1
)

rmdir /q /s "%ProgramData%\Microsoft OneDrive" > nul 2>&1
rmdir /q /s "%ProgramFiles%\Microsoft OneDrive" > nul 2>&1
rmdir /q /s "%ProgramFiles(x86)%\Microsoft OneDrive" > nul 2>&1
rmdir /q /s "%LOCALAPPDATA%\Microsoft\OneDrive" > nul 2>&1

for /f "usebackq delims=" %%a in (`dir /b /a:d "%SystemDrive%\Users"`) do (
    rmdir /q /s "%SystemDrive%\Users\%%a\AppData\Local\Microsoft\OneDrive" > nul 2>&1
    dir /a:o /s "%SystemDrive%\Users\%%a\OneDrive" > nul 2>&1
    if errorlevel 1 (
        rmdir /q /s "%SystemDrive%\Users\%%a\OneDrive" > nul 2>&1
    ) else (
        echo WARNING: kept "%SystemDrive%\Users\%%a\OneDrive" - it holds cloud-only files. Sync them elsewhere first, then delete manually.
    )
    del /q /f "%SystemDrive%\Users\%%a\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OneDrive.lnk" > nul 2>&1
    del /q /f "%SystemDrive%\Users\%%a\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\OneDrive*.lnk" > nul 2>&1
    del /q /f "%SystemDrive%\Users\%%a\Desktop\OneDrive.lnk" > nul 2>&1
    del /q /f "%SystemDrive%\Users\%%a\Desktop\OneDrive*.lnk" > nul 2>&1
    del /q /f "%SystemDrive%\Users\%%a\Desktop\OneDrive*.url" > nul 2>&1
)
del /q /f "%ProgramData%\Microsoft\Windows\Start Menu\Programs\OneDrive*.lnk" > nul 2>&1

reg delete "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\OneDrive" /f > nul 2>&1
reg delete "HKLM\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\OneDrive" /f > nul 2>&1

for /f "usebackq delims=" %%a in (`reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager" ^| findstr /i /c:"OneDrive"`) do reg delete "%%a" /f > nul 2>&1

for %%t in ("\Microsoft\Windows\OneDrive\OneDrive Reporting Task" "\Microsoft\Windows\OneDrive\OneDrive Standalone Update Task") do schtasks /delete /tn %%t /f > nul 2>&1

for /f "usebackq delims=" %%s in (`reg query HKU 2^>nul ^| findstr /r "S-1-5-21-[0-9]*-[0-9]*-[0-9]*$"`) do (
    for /f "usebackq delims=" %%a in (`reg query "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\BannerStore" 2^>nul ^| findstr /i /c:"OneDrive" 2^>nul`) do reg delete "%%a" /f > nul 2>&1
    for /f "usebackq delims=" %%a in (`reg query "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\AutoplayHandlers\Handlers" 2^>nul ^| findstr /i /c:"OneDrive" 2^>nul`) do reg delete "%%a" /f > nul 2>&1
    for /f "usebackq delims=" %%a in (`reg query "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths" 2^>nul ^| findstr /i /c:"OneDrive" 2^>nul`) do reg delete "%%a" /f > nul 2>&1
    for /f "usebackq delims=" %%a in (`reg query "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall" 2^>nul ^| findstr /i /c:"OneDrive" 2^>nul`) do reg delete "%%a" /f > nul 2>&1
    for /f "usebackq delims=" %%a in (`reg query "%%s\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall" 2^>nul ^| findstr /i /c:"OneDrive" 2^>nul`) do reg delete "%%a" /f > nul 2>&1
    reg add "%%s\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /v "System.IsPinnedToNameSpaceTree" /t REG_DWORD /d "0" /f > nul 2>&1
    reg add "%%s\SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /v "System.IsPinnedToNameSpaceTree" /t REG_DWORD /d "0" /f > nul 2>&1
    reg delete "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /f > nul 2>&1
    reg delete "%%s\Environment" /v "OneDrive" /f > nul 2>&1
    reg delete "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" /v "OneDriveSetup" /f > nul 2>&1
    reg delete "%%s\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" /v "OneDrive" /f > nul 2>&1
    reg delete "%%s\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\TrayNotify" /v "IconStreams" /f > nul 2>&1
    reg delete "%%s\SOFTWARE\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\TrayNotify" /v "PastIconsStream" /f > nul 2>&1
)

reg unload "HKU\PlaybookDefault" > nul 2>&1
set "OD_WASLOADED=1"
reg query "HKU\PlaybookDefault" > nul 2>&1
if errorlevel 1 (
    set "OD_WASLOADED=0"
    reg load "HKU\PlaybookDefault" "%SystemDrive%\Users\Default\NTUSER.DAT" > nul 2>&1
)
reg delete "HKU\PlaybookDefault\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" /v "OneDriveSetup" /f > nul 2>&1
reg delete "HKU\PlaybookDefault\SOFTWARE\Microsoft\Windows\CurrentVersion\Run" /v "OneDrive" /f > nul 2>&1
reg add "HKU\PlaybookDefault\SOFTWARE\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /v "System.IsPinnedToNameSpaceTree" /t REG_DWORD /d "0" /f > nul 2>&1
reg add "HKU\PlaybookDefault\SOFTWARE\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /v "System.IsPinnedToNameSpaceTree" /t REG_DWORD /d "0" /f > nul 2>&1
reg delete "HKU\PlaybookDefault\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}" /f > nul 2>&1
if "%OD_WASLOADED%"=="0" reg unload "HKU\PlaybookDefault" > nul 2>&1

exit /b
