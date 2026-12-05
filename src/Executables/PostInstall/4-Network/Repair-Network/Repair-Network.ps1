if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
foreach ($s in @('lmhosts','RmSvc','WdiServiceHost','NcbService','Netman','netprofm','WwanSvc')) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$s" -Name 'Start' -Value 3 -Type DWord -Force
}
foreach ($s in @('LanmanWorkstation','Dhcp','DPS','NlaSvc','nsi','Wcmsvc','Winmgmt','WlanSvc','BFE','Dnscache')) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$s" -Name 'Start' -Value 2 -Type DWord -Force
}
foreach ($s in @('WinHttpAutoProxySvc','vwifibus','vwififlt','vwifimp')) {
    Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$s" -Name 'Start' -Value 3 -Type DWord -Force
}
Set-ItemProperty -Path 'HKLM:\Software\Policies\Microsoft\Windows\NetworkConnectivityStatusIndicator' -Name 'NoActiveProbe' -Value 0 -Type DWord -Force
Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Services\NlaSvc\Parameters\Internet' -Name 'EnableActiveProbing' -Value 1 -Type DWord -Force
try { Start-Service Dhcp, Dnscache, NlaSvc, WlanSvc -ErrorAction SilentlyContinue } catch {}
ipconfig /release 2>$null | Out-Null
ipconfig /renew 2>$null | Out-Null
arp -d * 2>$null | Out-Null
nbtstat -R 2>$null | Out-Null
nbtstat -RR 2>$null | Out-Null
ipconfig /flushdns 2>$null | Out-Null
ipconfig /registerdns 2>$null | Out-Null
Write-Host 'Network stack repaired - reboot recommended'