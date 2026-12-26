param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Same values as the wizard option "Disable Automatic Maintenance" (maintenance.yml).
$ErrorActionPreference = 'SilentlyContinue'
$m = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance'
$d = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\ScheduledDiagnostics'
if ($Mode -eq 'Status') {
    $v = (Get-ItemProperty $m -ErrorAction SilentlyContinue).MaintenanceDisabled; 'DET|v_maint|' + $(if ($v -eq 1) { 'off' } else { 'on' })
    exit 0
}
if ($Mode -eq 'On') {
    Remove-ItemProperty -Path $m -Name MaintenanceDisabled -Force -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $d -Name EnabledExecution -Force -ErrorAction SilentlyContinue
    Write-Output 'Automatic Maintenance restored to Windows default'
} else {
    New-Item -Path $d -Force | Out-Null
    Set-ItemProperty -Path $m -Name MaintenanceDisabled -Value 1 -Type DWord -Force
    Set-ItemProperty -Path $d -Name EnabledExecution -Value 0 -Type DWord -Force
    Write-Output 'Automatic Maintenance and scheduled diagnostics disabled'
}
exit 0
