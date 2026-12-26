param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# The same value as Settings > System > Display > Graphics > Optimizations for windowed games. Other options in the text stay.
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$s = [string](Get-ItemProperty -LiteralPath $k -Name DirectXUserGlobalSettings -ErrorAction SilentlyContinue).DirectXUserGlobalSettings
if ($Mode -eq 'Status') {
    'DET|windowed_games|' + $(if ($s -match '(^|;)\s*SwapEffectUpgradeEnable=1') { 'on' } else { 'off' })
    exit 0
}
if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
$rest = @($s.Split(';') | Where-Object { $_.Trim() -and $_ -notmatch '^\s*SwapEffectUpgradeEnable=' })
$new = (@($rest) + ('SwapEffectUpgradeEnable=' + $(if ($Mode -eq 'On') { 1 } else { 0 }))) -join ';'
Set-ItemProperty -LiteralPath $k -Name DirectXUserGlobalSettings -Value ($new + ';') -Type String -Force
if ($Mode -eq 'On') {
    Write-Output 'Optimizations for windowed games on (restart the game)'
} else {
    Write-Output 'Optimizations for windowed games off (restart the game)'
}
exit 0
