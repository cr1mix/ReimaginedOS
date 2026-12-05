param([ValidateSet('On','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $k = Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend'
    if ($k) { 'DET|sec_defrestore|possible' } else { 'DET|sec_defrestore|nokeys' }
    exit 0
}
$restored = 0
foreach ($dd in @('C:\ReimaginedOS-ServiceBackup\DefenderKeys', (Join-Path $env:ProgramData 'ReimaginedOS\DefenderBackup'))) {
    if (Test-Path -LiteralPath $dd) {
        Get-ChildItem -LiteralPath $dd -Filter '*.reg' -ErrorAction SilentlyContinue | ForEach-Object {
            try { reg import $_.FullName 2>&1 | Out-Null; $restored++} catch {}
        }
    }
}
foreach ($p in @('DisableAntiSpyware','DisableAntiVirus','UILockdown','DisableSpecialDetection')) {
    try { Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows Defender' -Name $p -Force -ErrorAction SilentlyContinue } catch {}
}
try { Remove-Item -LiteralPath 'C:\ReimaginedOS-ServiceBackup\defender-tamper-blocked.txt' -Force -ErrorAction SilentlyContinue } catch {}
try { Remove-Item -LiteralPath 'C:\ReimaginedOS-TAMPER-BLOCKED.txt' -Force -ErrorAction SilentlyContinue } catch {}
try { & schtasks.exe /delete /tn 'ReimaginedOSDefenderRetry' /f 2>&1 | Out-Null } catch {}
try { & schtasks.exe /delete /tn 'ReimaginedOSDefenderCleanup' /f 2>&1 | Out-Null } catch {}
try {
    Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\Dism.exe') -ArgumentList '/Online','/Cleanup-Image','/RestoreHealth','/NoRestart' -WindowStyle Hidden -ErrorAction Stop | Out-Null
} catch {}
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\ReimaginedOS\State' -Name 'defender' -Force -ErrorAction SilentlyContinue
exit 0