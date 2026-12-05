param([ValidateSet('Normal','Minimal','Network','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v = & bcdedit.exe /enum '{current}' 2>$null | Select-String -Pattern 'safeboot' | Select-Object -First 1 } catch { $v = $null }
    if ($v) { 'DET|sys_safemode|' + $v.Line.Trim() } else { 'DET|sys_safemode|normal' }
    exit 0
}
if ($Mode -eq 'Normal') {
    & bcdedit.exe /deletevalue '{current}' safeboot 2>&1 | Out-Null
    Write-Output 'next boot: NORMAL (safeboot flag removed - reboot to apply)'
} elseif ($Mode -eq 'Network') {
    & bcdedit.exe /set '{current}' safeboot network 2>&1 | Out-Null
    Write-Output 'next boot: SAFE MODE WITH NETWORKING - reboot to apply, re-run Normal after'
} else {
    & bcdedit.exe /set '{current}' safeboot minimal 2>&1 | Out-Null
    Write-Output 'next boot: SAFE MODE MINIMAL - reboot to apply, re-run Normal after'
}
exit 0