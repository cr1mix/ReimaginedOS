param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Same value as the wizard option "Small taskbar buttons". Only Windows 11 21H2 (22000) still reads it.
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
if ($Mode -eq 'Status') {
    $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).TaskbarSi; 'DET|v_tbsmall|' + $(if ($v -eq 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -Path $k -Name TaskbarSi -Value 0 -Type DWord -Force; Write-Output 'Small taskbar buttons enabled (sign out to apply)'
} else {
    Remove-ItemProperty -Path $k -Name TaskbarSi -Force -ErrorAction SilentlyContinue; Write-Output 'Taskbar button size restored to Windows default'
}
exit 0
