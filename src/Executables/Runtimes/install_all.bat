@echo off
CD /d %~dp0


set IS_X64=0
if "%PROCESSOR_ARCHITECTURE%"=="AMD64" set IS_X64=1
if "%PROCESSOR_ARCHITEW6432%"=="AMD64" set IS_X64=1
if "%PROCESSOR_ARCHITECTURE%"=="ARM64" set IS_X64=1

if "%IS_X64%" == "1" goto X64

echo 2005...
if exist vcredist2005_x86.exe start "" /wait vcredist2005_x86.exe /q

echo 2008...
if exist vcredist2008_x86.exe start "" /wait vcredist2008_x86.exe /qb

echo 2010...
if exist vcredist2010_x86.exe start "" /wait vcredist2010_x86.exe /passive /norestart

echo 2012...
if exist vcredist2012_x86.exe start "" /wait vcredist2012_x86.exe /passive /norestart

echo 2013...
if exist vcredist2013_x86.exe start "" /wait vcredist2013_x86.exe /passive /norestart

echo v14 (2015-2026) ...
if exist vcredist_v14.x86.exe start "" /wait vcredist_v14.x86.exe /passive /norestart

goto END

:X64

echo 2005...
if exist vcredist2005_x86.exe start "" /wait vcredist2005_x86.exe /q
if exist vcredist2005_x64.exe start "" /wait vcredist2005_x64.exe /q

echo 2008...
if exist vcredist2008_x86.exe start "" /wait vcredist2008_x86.exe /qb
if exist vcredist2008_x64.exe start "" /wait vcredist2008_x64.exe /qb

echo 2010...
if exist vcredist2010_x86.exe start "" /wait vcredist2010_x86.exe /passive /norestart
if exist vcredist2010_x64.exe start "" /wait vcredist2010_x64.exe /passive /norestart

echo 2012...
if exist vcredist2012_x86.exe start "" /wait vcredist2012_x86.exe /passive /norestart
if exist vcredist2012_x64.exe start "" /wait vcredist2012_x64.exe /passive /norestart

echo 2013...
if exist vcredist2013_x86.exe start "" /wait vcredist2013_x86.exe /passive /norestart
if exist vcredist2013_x64.exe start "" /wait vcredist2013_x64.exe /passive /norestart

echo v14 (2015-2026) ...
if exist vcredist_v14.x86.exe start "" /wait vcredist_v14.x86.exe /passive /norestart
if exist vcredist_v14.x64.exe start "" /wait vcredist_v14.x64.exe /passive /norestart

goto END

:END

echo DirectX June 2010 (legacy D3DX/XAudio libraries for older games)...
if exist directx_Jun2010_redist.exe (
    directx_Jun2010_redist.exe /Q /T:"%TEMP%\dxredist2010"
    if exist "%TEMP%\dxredist2010\DXSETUP.exe" start "" /wait "%TEMP%\dxredist2010\DXSETUP.exe" /silent
    rmdir /s /q "%TEMP%\dxredist2010" >nul 2>&1
) else (
    echo directx_Jun2010_redist.exe missing, skipping
)

echo.
echo Installation completed successfully

exit /b 0
