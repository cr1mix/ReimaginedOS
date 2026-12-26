param([ValidateSet('OptIn','AlwaysOn','AlwaysOff','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# AlwaysOn has its own mode, so a PC that used it can go back to it.
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $v = & bcdedit.exe /enum '{current}' 2>$null | Select-String -Pattern '^nx\s+(\S+)' | Select-Object -First 1
    'DET|cpu_dep|' + $(if ($v) { $v.Matches[0].Groups[1].Value } else { 'OptIn' })
    exit 0
}
& bcdedit.exe /set '{current}' nx $Mode 2>&1 | Out-Null
switch ($Mode) {
    'AlwaysOff' { Write-Output 'DEP OFF (AlwaysOff - reboot to apply, anticheats will NOT launch)' }
    'AlwaysOn' { Write-Output 'DEP always on, for every program (reboot to apply)' }
    default { Write-Output 'DEP OptIn (reboot to apply - Vanguard/FaceIt compatible)' }
}
exit 0
