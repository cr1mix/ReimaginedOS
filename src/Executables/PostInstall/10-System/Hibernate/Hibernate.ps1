param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Says why when the PC cannot hibernate, instead of reporting success.
$ErrorActionPreference = 'SilentlyContinue'
function Get-Hib { $pk = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power'; $he = $pk.HibernateEnabled; if ($null -eq $he) { $he = $pk.HibernateEnabledDefault }; $he }
if ($Mode -eq 'Status') {
    $he = Get-Hib
    'DET|hibernate|' + $(if ($null -eq $he) {'unknown'} elseif ($he -eq 1) {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    $o = (powercfg /hibernate on 2>&1 | Out-String).Trim()
    if ((Get-Hib) -ne 1) {
        $why = (powercfg /a 2>&1 | Out-String) -split "`r?`n" | Where-Object { $_ -match 'not support hibernation|disabled hibernation|hibernation is not' } | Select-Object -First 1
        Write-Output ('Hibernation is not available on this PC: ' + $(if ($why) { $why.Trim() } elseif ($o) { $o } else { 'powercfg refused it' }))
        exit 1
    }
    Write-Output 'Hibernate enabled'
} else {
    powercfg /hibernate off | Out-Null
    Write-Output 'Hibernate disabled'
}
exit 0
