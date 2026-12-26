param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Printing services as one switch. Off saves each start type first; On puts the saved values back, or the
# Windows default when nothing was saved. sc.exe applies the start type right away.
$ErrorActionPreference = 'SilentlyContinue'
$Label = 'Printing'
$Primary = 'Spooler'
# service = start type on stock Windows (0 boot, 1 system, 2 automatic, 3 manual, 4 disabled)
$Services = [ordered]@{
    'Spooler' = 2
    'PrintNotify' = 3
    'PrintWorkflowUserSvc' = 3
    'StiSvc' = 3
    'usbprint' = 3
    'McpManagementService' = 3
    'PrintScanBrokerService' = 3
    'PrintDeviceConfigurationService' = 3
}
$base = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$bk = 'HKLM:\SOFTWARE\ReimaginedOS\ToolBox\ServiceBackup\Printing'
$scName = @{ 0 = 'boot'; 1 = 'system'; 2 = 'auto'; 3 = 'demand'; 4 = 'disabled' }
function Get-Start([string]$s) { (Get-ItemProperty -LiteralPath "$base\$s" -Name Start -ErrorAction SilentlyContinue).Start }
function Set-Start([string]$s, [int]$v) {
    sc.exe config $s start= $($scName[$v]) | Out-Null
    # drivers and per-user service templates refuse some sc.exe start types: the registry value is the fallback
    if ((Get-Start $s) -ne $v) { Set-ItemProperty -LiteralPath "$base\$s" -Name Start -Value $v -Type DWord -Force }
}

if ($Mode -eq 'Status') {
    $v = Get-Start $Primary
    'DET|svc_' + $Primary.ToLower() + '|' + $(if ($null -eq $v -or $v -eq 4) { 'off' } else { 'on' })
    exit 0
}
if ($null -eq (Get-Start $Primary)) {
    Write-Output "$Label is not part of this Windows installation ($Primary is missing)."
    exit 1
}

if ($Mode -eq 'On') {
    $saved = Get-ItemProperty -LiteralPath $bk
    # start types from the playbook's first run
    $defs = @{}; $cur = ''
    foreach ($l in @(Get-Content -LiteralPath 'C:\ReimaginedOS-ServiceBackup\windows-default-services.reg')) {
        if ($l -match '\\Services\\([^\]]+)\]') { $cur = $Matches[1] } elseif ($cur -and $l -match '"Start"=dword:([0-9a-fA-F]+)') { $defs[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = '' }
    }
    foreach ($s in $Services.Keys) {
        if ($null -eq (Get-Start $s)) { continue }
        $v = if ($null -ne $saved.$s) { [int]$saved.$s } elseif ($defs.ContainsKey($s) -and $defs[$s] -ne 4) { $defs[$s] } else { [int]$Services[$s] }
        Set-Start $s $v
    }
    Remove-Item -LiteralPath $bk -Recurse -Force
    foreach ($f in 'Printing-Foundation-Features', 'Printing-Foundation-InternetPrinting-Client', 'Printing-PrintToPDFServices-Features') { Dism.exe /Online /Enable-Feature /FeatureName:$f /NoRestart /Quiet | Out-Null }
    if ((Get-Start $Primary) -eq 2) { sc.exe start $Primary | Out-Null }
    if ((Get-Start $Primary) -eq 4) { Write-Output "$Label could not be turned on."; exit 1 }
    Write-Output 'Services set back to their start type (Windows default)'
} else {
    if (-not (Test-Path $bk)) { New-Item -Path $bk -Force | Out-Null }
    $saved = Get-ItemProperty -LiteralPath $bk
    foreach ($s in $Services.Keys) {
        $v = Get-Start $s
        if ($null -eq $v) { continue }
        if ($v -ne 4 -and $null -eq $saved.$s) { Set-ItemProperty -LiteralPath $bk -Name $s -Value $v -Type DWord -Force }
        Set-Start $s 4
        sc.exe stop $s | Out-Null
    }
    foreach ($f in 'Printing-Foundation-InternetPrinting-Client', 'Printing-PrintToPDFServices-Features') { Dism.exe /Online /Disable-Feature /FeatureName:$f /NoRestart /Quiet | Out-Null }
    if ((Get-Start $Primary) -ne 4) { Write-Output "$Label could not be turned off."; exit 1 }
    Write-Output 'Services disabled and stopped'
}
exit 0
