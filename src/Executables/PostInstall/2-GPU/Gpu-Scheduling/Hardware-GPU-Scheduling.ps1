param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -ErrorAction Stop).HwSchMode } catch { $v=1 }; 'DET|gpu_hwsch|' + $(if($v -eq 2){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -Value 2 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'Hardware GPU scheduling enabled (reboot required)'
} else {
                    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'Hardware GPU scheduling disabled (reboot required)'
}
exit 0