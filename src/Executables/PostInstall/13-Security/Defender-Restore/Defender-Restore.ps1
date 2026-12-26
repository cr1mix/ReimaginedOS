param([ValidateSet('On','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $k = Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\WinDefend'
    if ($k) { 'DET|sec_defrestore|possible' } else { 'DET|sec_defrestore|nokeys' }
    exit 0
}
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$restored = 0
foreach ($dd in @('C:\ReimaginedOS-ServiceBackup\DefenderKeys', (Join-Path $env:ProgramData 'ReimaginedOS\DefenderBackup'))) {
    if (Test-Path -LiteralPath $dd) {
        Get-ChildItem -LiteralPath $dd -Filter '*.reg' -ErrorAction SilentlyContinue | ForEach-Object {
            try { reg import $_.FullName 2>&1 | Out-Null; $restored++} catch {}
        }
    }
}
# Backups made by 0.2.0 were saved after the services had been disabled. Put the Windows start types back where that is the case.
$start = @{ WinDefend = 2; WdNisSvc = 3; SecurityHealthService = 3; wscsvc = 2; Sense = 3; MDCoreSvc = 2; MsSecCore = 3; MsSecWfp = 3; MsSecFlt = 3; SgrmBroker = 2; SgrmAgent = 3; webthreatdefsvc = 3; webthreatdefusersvc = 2; WdBoot = 0; WdFilter = 0; WdNisDrv = 3 }
foreach ($n in $start.Keys) {
    $k = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $n
    if ((Get-ItemProperty -LiteralPath $k -Name Start -ErrorAction SilentlyContinue).Start -eq 4) { Set-ItemProperty -LiteralPath $k -Name Start -Value $start[$n] -Type DWord -Force }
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