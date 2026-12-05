param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$u = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'
if ($Mode -eq 'Status') {
    try { $p = (Get-ItemProperty -LiteralPath $pol -Name 'LetAppsRunInBackground' -ErrorAction Stop).LetAppsRunInBackground } catch { $p = $null }
    try { $g = (Get-ItemProperty -LiteralPath $u -Name 'GlobalUserDisabled' -ErrorAction Stop).GlobalUserDisabled } catch { $g = 0 }
    'DET|proc_bgapps|' + $(if ($p -eq 2 -or $g -eq 1) { 'off' } else { 'on' })
    exit 0
}
if ($Mode -eq 'On') {
    Remove-ItemProperty -Path $pol -Name 'LetAppsRunInBackground' -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath $u) { Set-ItemProperty -Path $u -Name 'GlobalUserDisabled' -Value 0 -Type DWord -Force }
    Write-Output 'Background apps allowed (Windows default)'
} else {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force | Out-Null }
    Set-ItemProperty -Path $pol -Name 'LetAppsRunInBackground' -Value 2 -Type DWord -Force
    if (-not (Test-Path -LiteralPath $u)) { New-Item -Path $u -Force | Out-Null }
    Set-ItemProperty -Path $u -Name 'GlobalUserDisabled' -Value 1 -Type DWord -Force
    Write-Output 'Background apps blocked (playbook default)'
}
exit 0
