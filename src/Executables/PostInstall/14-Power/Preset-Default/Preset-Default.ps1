if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$key='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
Remove-ItemProperty -Path $key -Name Win32PrioritySeparation -ErrorAction SilentlyContinue
$mm='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
Remove-ItemProperty -Path $mm -Name SystemResponsiveness -ErrorAction SilentlyContinue
$t='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
if (Test-Path -LiteralPath $t) { Set-ItemProperty -Path $t -Name 'Scheduling Category' -Value 'Medium' -Type String -Force }
Write-Output 'Windows default priority restored - reboot recommended'
exit 0