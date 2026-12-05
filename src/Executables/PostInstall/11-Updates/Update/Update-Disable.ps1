if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$plan = [ordered]@{ wuauserv = 4; UsoSvc = 4; WaaSMedicSvc = 4; BITS = 3; DoSvc = 3 }
$done = @(); $denied = @()
foreach ($n in $plan.Keys) {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$n"
    if (-not (Test-Path -LiteralPath $key)) { continue }
    if ($plan[$n] -eq 4) { Stop-Service $n -Force -ErrorAction SilentlyContinue }
    try { Set-ItemProperty -LiteralPath $key -Name 'Start' -Value $plan[$n] -Type DWord -Force -ErrorAction Stop; $done += $n } catch { $denied += $n }
}
if (-not (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU')) { New-Item -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Force -ErrorAction SilentlyContinue | Out-Null }
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Name NoAutoUpdate -Value 1 -Type DWord -Force
reg add 'HKLM\SOFTWARE\ReimaginedOS\State' /v 'wu' /t REG_SZ /d off /f *>$null
if ($denied.Count -gt 0) { Write-Output ('note: Windows protects these services, they were not changed (the NoAutoUpdate policy still applies): ' + ($denied -join ', ')) }
Write-Output ('Windows Update disabled (reversible with Update-Enable) - reboot recommended: ' + ($done -join ', '))
