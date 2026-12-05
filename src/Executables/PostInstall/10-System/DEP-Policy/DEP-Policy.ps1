param([ValidateSet('OptIn','AlwaysOff','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v = & bcdedit.exe /enum '{current}' 2>$null | Select-String -Pattern '^nx\s' | Select-Object -First 1 } catch { $v = $null }
    if ($v) { 'DET|cpu_dep|' + $v.Line.Trim() } else { 'DET|cpu_dep|OptIn' }
    exit 0
}
if ($Mode -eq 'AlwaysOff') {
    & bcdedit.exe /set '{current}' nx AlwaysOff 2>&1 | Out-Null
    Write-Output 'DEP OFF (AlwaysOff - reboot to apply, anticheats will NOT launch)'
} else {
    & bcdedit.exe /set '{current}' nx OptIn 2>&1 | Out-Null
    Write-Output 'DEP OptIn (reboot to apply - Vanguard/FaceIt compatible)'
}
exit 0