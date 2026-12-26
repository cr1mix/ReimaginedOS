param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    'DET|app_taskmgr|' + $(if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'ReimaginedOS\Apps\reimaginedos_taskmgr.exe')) { 'on' } else { 'off' })
    exit 0
}
& (Join-Path (Split-Path $PSScriptRoot) 'ReimaginedOS-App.ps1') -App taskmgr -Mode $Mode
if ($LASTEXITCODE -ne 0) { exit 1 }
if ($Mode -eq 'On') {
    Write-Output 'Installed, with a Start menu shortcut'
} else {
    Write-Output 'Not installed'
}
exit 0
