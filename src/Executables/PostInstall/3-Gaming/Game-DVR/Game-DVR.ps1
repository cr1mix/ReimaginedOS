param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR'
$cap = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'
$gcs = 'HKCU:\System\GameConfigStore'
$pm = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\ApplicationManagement\AllowGameDVR'
if ($Mode -eq 'Status') {
    try { $p = (Get-ItemProperty -LiteralPath $pol -Name 'AllowGameDVR' -ErrorAction Stop).AllowGameDVR } catch { $p = $null }
    try { $u = (Get-ItemProperty -LiteralPath $gcs -Name 'GameDVR_Enabled' -ErrorAction Stop).GameDVR_Enabled } catch { $u = $null }
    'DET|game_dvr|' + $(if ($p -eq 0 -or $u -eq 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    if (-not (Test-Path -LiteralPath $pol)) { New-Item -Path $pol -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $pol -Name 'AllowGameDVR' -Value 0 -Type DWord -Force
    if (-not (Test-Path -LiteralPath $cap)) { New-Item -Path $cap -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $cap -Name 'AppCaptureEnabled' -Value 0 -Type DWord -Force
    if (-not (Test-Path -LiteralPath $gcs)) { New-Item -Path $gcs -Force -ErrorAction SilentlyContinue | Out-Null }
    Set-ItemProperty -Path $gcs -Name 'GameDVR_Enabled' -Value 0 -Type DWord -Force
    Write-Output 'Game DVR background recording disabled (Game Bar overlay still opens)'
} else {
    Remove-ItemProperty -Path $pol -Name 'AllowGameDVR' -ErrorAction SilentlyContinue
    foreach ($n in @('AudioCaptureEnabled', 'CursorCaptureEnabled', 'MicrophoneCaptureEnabled')) { Remove-ItemProperty -Path $pol -Name $n -ErrorAction SilentlyContinue }
    Remove-ItemProperty -Path $cap -Name 'AppCaptureEnabled' -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $cap -Name 'GameDVR_FSEBehaviorMode' -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $gcs -Name 'GameDVR_Enabled' -Value 1 -Type DWord -Force
    if (Test-Path -LiteralPath $pm) { Set-ItemProperty -Path $pm -Name 'value' -Value 1 -Type DWord -Force }
    Write-Output 'Game DVR recording restored (Windows default)'
}
exit 0
