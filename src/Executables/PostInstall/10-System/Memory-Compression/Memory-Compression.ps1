param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Memory compression runs inside SysMain, which the Balanced, Extreme and Baremetal presets turn off: On says so.
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-MMAgent).MemoryCompression } catch { $v=$true }; 'DET|proc_memcomp|' + $(if($v){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\SysMain').Start -eq 4) {
        Write-Output 'Memory compression needs the SysMain service: turn on SysMain (Superfetch) under Services first.'
        exit 1
    }
    Enable-MMAgent -MemoryCompression
    if (-not (Get-MMAgent).MemoryCompression) { Write-Output 'Memory compression could not be turned on.'; exit 1 }
    Write-Output 'Memory compression enabled'
} else {
    Disable-MMAgent -MemoryCompression
    Write-Output 'Memory compression disabled'
}
exit 0
