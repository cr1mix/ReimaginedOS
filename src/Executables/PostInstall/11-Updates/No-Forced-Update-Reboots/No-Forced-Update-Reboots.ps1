param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction Stop).NoAutoRebootWithLoggedOnUsers } catch { $v=$null }; 'DET|win_noautorestart|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    $au = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'; if (-not (Test-Path -LiteralPath $au)) { New-Item -Path $au -Force -ErrorAction SilentlyContinue | Out-Null }; Set-ItemProperty -Path $au -Name 'NoAutoRebootWithLoggedOnUsers' -Value 1 -Type DWord -Force; Write-Output 'Forced auto-restart for updates prevented (user notified, never forced)'
} else {
    $au = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'; Remove-ItemProperty -Path $au -Name 'NoAutoRebootWithLoggedOnUsers' -ErrorAction SilentlyContinue; Write-Output 'Auto-restart policy removed (Windows default)'
}
exit 0