param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# 0.2.0 set the start type to "DemandStart", which Windows PowerShell rejects: BITS stayed disabled. sc.exe applies right away.
$ErrorActionPreference = 'SilentlyContinue'
function Get-BitsStart { (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\BITS' -Name Start).Start }
if ($Mode -eq 'Status') {
    'DET|svc_bits|' + $(if ((Get-BitsStart) -eq 4) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    sc.exe stop bits | Out-Null
    sc.exe config bits start= disabled | Out-Null
    if ((Get-BitsStart) -ne 4) { Write-Output 'BITS could not be disabled.'; exit 1 }
    Write-Output 'Background Intelligent Transfer Service (BITS) disabled'
} else {
    sc.exe config bits start= demand | Out-Null
    if ((Get-BitsStart) -ne 3) { Write-Output 'BITS could not be set back to manual start.'; exit 1 }
    Write-Output 'BITS restored to demand start (manual)'
}
exit 0
