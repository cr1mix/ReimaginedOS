param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
if ($Mode -eq 'Status') {
    $v = (Get-ItemProperty -LiteralPath $k -Name LaunchTo -ErrorAction SilentlyContinue).LaunchTo; 'DET|v_thispc|' + $(if ($v -eq 1) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -LiteralPath $k -Name LaunchTo -Value 1 -Type DWord -Force
    Write-Output 'File Explorer opens on This PC'
} else {
    Remove-ItemProperty -LiteralPath $k -Name LaunchTo -Force -ErrorAction SilentlyContinue
    Write-Output 'File Explorer opens on Home or Quick access (Windows default)'
}
exit 0
