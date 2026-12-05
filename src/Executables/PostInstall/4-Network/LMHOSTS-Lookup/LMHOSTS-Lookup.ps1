param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters' -ErrorAction Stop).EnableLMHOSTS } catch { $v=1 }; 'DET|net_lmhost|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters' -Name 'EnableLMHOSTS' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'LMHOSTS lookup disabled'
} else {
                    Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters' -Name 'EnableLMHOSTS' -ErrorAction SilentlyContinue
                    Write-Output 'LMHOSTS lookup restored (Windows default)'
}
exit 0