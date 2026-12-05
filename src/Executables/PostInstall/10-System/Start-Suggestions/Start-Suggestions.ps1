param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$cd = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
$adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$eng = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement'
$cdNames = 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled', 'SubscribedContent-310093Enabled', 'SubscribedContent-338388Enabled',
           'SubscribedContent-338389Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled'
$advNames = 'Start_IrisRecommendations', 'Start_AccountNotifications', 'ShowSyncProviderNotifications'
if ($Mode -eq 'Status') {
    try { $s = (Get-ItemProperty -LiteralPath $cd -Name 'SystemPaneSuggestionsEnabled' -ErrorAction Stop).SystemPaneSuggestionsEnabled } catch { $s = 1 }
    try { $i = (Get-ItemProperty -LiteralPath $adv -Name 'Start_IrisRecommendations' -ErrorAction Stop).Start_IrisRecommendations } catch { $i = 1 }
    'DET|sys_suggest|' + $(if ($s -eq 0 -or $i -eq 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    foreach ($k in $cd, $adv, $eng) { if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null } }
    foreach ($n in $cdNames) { Set-ItemProperty -Path $cd -Name $n -Value 0 -Type DWord -Force }
    foreach ($n in $advNames) { Set-ItemProperty -Path $adv -Name $n -Value 0 -Type DWord -Force }
    Set-ItemProperty -Path $eng -Name 'ScoobeSystemSettingEnabled' -Value 0 -Type DWord -Force
    Write-Output 'Start, Settings, Explorer and lock-screen suggestions and account nags off (sign out to apply)'
} else {
    foreach ($n in $cdNames) { if (Test-Path -LiteralPath $cd) { Set-ItemProperty -Path $cd -Name $n -Value 1 -Type DWord -Force } }
    foreach ($n in $advNames) { Remove-ItemProperty -Path $adv -Name $n -ErrorAction SilentlyContinue }
    Remove-ItemProperty -Path $eng -Name 'ScoobeSystemSettingEnabled' -ErrorAction SilentlyContinue
    Write-Output 'Start suggestions restored'
}
exit 0
