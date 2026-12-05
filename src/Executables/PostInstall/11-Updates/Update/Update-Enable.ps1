if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$fallback = [ordered]@{ wuauserv = 3; UsoSvc = 2; DoSvc = 2; BITS = 3; WaaSMedicSvc = 3; InstallService = 3; PushToInstall = 3; uhssvc = 3 }
$delayed = @('UsoSvc', 'DoSvc')
$backup = @{}
$bk = 'C:\ReimaginedOS-ServiceBackup\windows-default-services.reg'
if (Test-Path -LiteralPath $bk) {
    $cur = $null
    foreach ($line in [IO.File]::ReadAllLines($bk)) {
        if ($line -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]\\]+)\]$') { $cur = $Matches[1]; continue }
        if ($cur -and $line -match '^"Start"=dword:([0-9a-fA-F]{8})$') { $backup[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = $null }
    }
}
$fixed = 0; $denied = @()
foreach ($n in $fallback.Keys) {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$n"
    if (-not (Test-Path -LiteralPath $key)) { continue }
    $want = $fallback[$n]
    if ($backup.ContainsKey($n) -and $backup[$n] -ne 4) { $want = $backup[$n] }
    try {
        Set-ItemProperty -LiteralPath $key -Name 'Start' -Value $want -Type DWord -Force -ErrorAction Stop
        if ($delayed -contains $n -and $want -eq 2) { Set-ItemProperty -LiteralPath $key -Name 'DelayedAutostart' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue }
        $fixed++
    } catch { $denied += $n }
}
foreach ($f in 'UpdateOrchestrator', 'WindowsUpdate', 'InstallService', 'WaaSMedic') {
    Get-ScheduledTask -TaskPath ('\Microsoft\Windows\' + $f + '\') -ErrorAction SilentlyContinue |
        Where-Object { $_.State -eq 'Disabled' } | Enable-ScheduledTask -ErrorAction SilentlyContinue | Out-Null
}
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
foreach ($n in 'DoNotConnectToWindowsUpdateInternetLocations', 'UpdateNotificationLevel', 'ExcludeWUDriversInQualityUpdate', 'AllowTemporaryEnterpriseFeatureControl') { Remove-ItemProperty -Path $pol -Name $n -ErrorAction SilentlyContinue }
foreach ($n in 'NoAutoUpdate', 'AUOptions', 'AutoInstallMinorUpdates') { Remove-ItemProperty -Path "$pol\AU" -Name $n -ErrorAction SilentlyContinue }
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Wow6432Node\Policies\Microsoft\Windows\WindowsUpdate\AU' -Name 'AutoInstallMinorUpdates' -ErrorAction SilentlyContinue
$ux = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
foreach ($n in 'PauseUpdatesStartTime', 'PauseUpdatesExpiryTime', 'PauseFeatureUpdatesStartTime', 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesStartTime', 'PauseQualityUpdatesEndTime', 'FlightSettingsMaxPauseDays', 'TrayIconVisibility', 'HideMCTLink', 'RestartNotificationsAllowed2', 'ExcludeWUDriversInQualityUpdate') { Remove-ItemProperty -Path $ux -Name $n -ErrorAction SilentlyContinue }
$ds = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'
Set-ItemProperty -Path $ds -Name 'SearchOrderConfig' -Value 1 -Type DWord -Force
Remove-ItemProperty -Path $ds -Name 'DontSearchWindowsUpdate' -ErrorAction SilentlyContinue
Start-Service wuauserv -ErrorAction SilentlyContinue
reg add 'HKLM\SOFTWARE\ReimaginedOS\State' /v 'wu' /t REG_SZ /d on /f *>$null
if ($denied.Count -gt 0) { Write-Output ('note: Windows protects these services, their start type was not changed: ' + ($denied -join ', ')) }
Write-Output ('Windows Update restored (Windows default): ' + $fixed + ' service(s), tasks, policies and pause cleared - reboot recommended')
