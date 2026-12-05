param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    $t = $null; try { $t = [string](Get-NetTeredoConfiguration -ErrorAction Stop).Type } catch {}
    if (-not $t) { try { $s = netsh interface teredo show state 2>$null | Out-String; if ($s -match 'disabled') { $t = 'Disabled' } } catch {} }
    'DET|net_teredo|' + $(if ($t -eq 'Disabled') {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    netsh interface teredo set state disabled | Out-Null; Write-Output 'Teredo IPv6 tunneling disabled (blocking unsolicited inbound)'
} else {
    netsh interface teredo set state default | Out-Null; Write-Output 'Teredo restored to default state'
}
exit 0