param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'
if ($Mode -eq 'Status') {
    try { $p = Get-ItemProperty $k -ErrorAction Stop; $off = $p.PowerThrottlingOff; $legacy = $p.DefaultPowerThrottlingPolicy } catch { $off = $null; $legacy = $null }
    'DET|power_throttle|' + $(if ($off -eq 1 -or $legacy -eq 0) {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $k -Name PowerThrottlingOff -Value 1 -Type DWord -Force
    Remove-ItemProperty -Path $k -Name DefaultPowerThrottlingPolicy -Force -ErrorAction SilentlyContinue
    Write-Output 'Power throttling disabled (background apps keep full CPU speed, slightly more power)'
} else {
    Remove-ItemProperty -Path $k -Name PowerThrottlingOff -Force -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $k -Name DefaultPowerThrottlingPolicy -Force -ErrorAction SilentlyContinue
    Write-Output 'Power throttling restored to Windows default'
}
exit 0
