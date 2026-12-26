param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Windows Search (indexer, search in Start and File Explorer) through the DisableSearch policy.
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'
$mdm = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\Search\DisableSearch'
if ($Mode -eq 'Status') {
    $v = (Get-ItemProperty -LiteralPath $pol -ErrorAction SilentlyContinue).DisableSearch
    $s = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WSearch' -ErrorAction SilentlyContinue).Start
    'DET|pol_disablesearch|' + $(if ($v -eq 1 -or $s -eq 4) { 'off' } else { 'on' })
    exit 0
}
if (-not (Test-Path $mdm)) { New-Item -Path $mdm -Force | Out-Null }
if ($Mode -eq 'On') {
    Remove-ItemProperty -LiteralPath $pol -Name DisableSearch -Force
    Set-ItemProperty -LiteralPath $mdm -Name value -Value 0 -Type DWord -Force
    # the wizard option "Disable Windows Search" also turned the service off (Windows: automatic, delayed)
    if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WSearch' -ErrorAction SilentlyContinue).Start -eq 4) { sc.exe config WSearch start= delayed-auto | Out-Null }
    Write-Output 'Windows Search on (Windows default). Restart the PC to finish.'
} else {
    if (-not (Test-Path $pol)) { New-Item -Path $pol -Force | Out-Null }
    Set-ItemProperty -LiteralPath $pol -Name DisableSearch -Value 1 -Type DWord -Force
    Set-ItemProperty -LiteralPath $mdm -Name value -Value 1 -Type DWord -Force
    Write-Output 'Windows Search off by policy. Restart the PC to finish.'
}
exit 0
