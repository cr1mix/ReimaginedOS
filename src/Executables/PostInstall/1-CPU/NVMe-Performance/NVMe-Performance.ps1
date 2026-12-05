param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device' -ErrorAction Stop).IdlePowerMode } catch { $v=$null }; 'DET|cpu_deep|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    $p = 'HKLM:\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device'
                    if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $p -Name 'IdlePowerMode' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'NVMe max performance on (APST low-power off) - reboot required'
} else {
                    Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device' -Name 'IdlePowerMode' -ErrorAction SilentlyContinue
                    Write-Output 'NVMe low-power states restored to Windows defaults - reboot required'
}
exit 0