param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
$user = 'HKCU:\Software\Microsoft\Clipboard'
$legacy = 'HKCU:\Software\Policies\Microsoft\Windows\System'
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $pol -Name 'AllowCrossDeviceClipboard' -ErrorAction Stop).AllowCrossDeviceClipboard } catch { $v = $null }
    'DET|priv_clip|' + $(if ($v -eq 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $pol -Name 'AllowCrossDeviceClipboard' -Value 0 -Type DWord -Force
    if (-not (Test-Path -LiteralPath $user)) { New-Item -Path $user -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $user -Name 'EnableCloudClipboard' -Value 0 -Type DWord -Force
    Remove-ItemProperty -Path $legacy -Name 'EnableCloudClipboard' -ErrorAction SilentlyContinue
    Write-Output 'Cloud clipboard sync blocked (machine policy)'
} else {
    Remove-ItemProperty -Path $pol -Name 'AllowCrossDeviceClipboard' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $user -Name 'EnableCloudClipboard' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $legacy -Name 'EnableCloudClipboard' -ErrorAction SilentlyContinue
    Write-Output 'Cloud clipboard restored (Windows default: off until you turn on sync in Settings)'
}
exit 0
