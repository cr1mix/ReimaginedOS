param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation'
if ($Mode -eq 'Status') { $v = (Get-ItemProperty -LiteralPath $k -Name RealTimeIsUniversal).RealTimeIsUniversal; 'DET|rtc_utc|' + $(if ($v -eq 1) {'on'} else {'off'}); exit 0 }
if ($Mode -eq 'On') {
    Set-ItemProperty -LiteralPath $k -Name RealTimeIsUniversal -Value 1 -Type DWord -Force
    Write-Output 'Hardware clock in UTC (Linux dual-boot only) - reboot'
} else {
    Remove-ItemProperty -LiteralPath $k -Name RealTimeIsUniversal -Force
    Write-Output 'Hardware clock in local time (Windows default) - reboot'
}
& w32tm.exe /resync 2>&1 | Out-Null
exit 0
