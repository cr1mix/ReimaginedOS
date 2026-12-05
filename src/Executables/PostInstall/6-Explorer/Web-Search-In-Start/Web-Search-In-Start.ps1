param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$m = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'
$u = 'HKCU:\Software\Policies\Microsoft\Windows\Explorer'
$s = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'
if ($Mode -eq 'Status') {
    $on = $false
    foreach ($k in $m, $u) { try { if ((Get-ItemProperty -LiteralPath $k -Name 'DisableSearchBoxSuggestions' -ErrorAction Stop).DisableSearchBoxSuggestions -eq 1) { $on = $true } } catch {} }
    'DET|v_websearch|' + $(if ($on) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    foreach ($k in $m, $u) {
        if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
        Set-ItemProperty -Path $k -Name 'DisableSearchBoxSuggestions' -Value 1 -Type DWord -Force
    }
    if (-not (Test-Path -LiteralPath $s)) { New-Item -Path $s -Force | Out-Null }
    Set-ItemProperty -Path $s -Name 'BingSearchEnabled' -Value 0 -Type DWord -Force
    Write-Output 'Web/Bing suggestions off in Start (playbook default)'
} else {
    foreach ($k in $m, $u) { Remove-ItemProperty -Path $k -Name 'DisableSearchBoxSuggestions' -ErrorAction SilentlyContinue }
    Remove-ItemProperty -Path $s -Name 'BingSearchEnabled' -ErrorAction SilentlyContinue
    Write-Output 'Web/Bing suggestions restored (Windows default, sign out to apply)'
}
exit 0
