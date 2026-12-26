param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# netsh applies the state through the IP Helper service a moment later: both sides wait for it.
$ErrorActionPreference = 'SilentlyContinue'
function Get-TeredoType {
    $t = $null; try { $t = [string](Get-NetTeredoConfiguration -ErrorAction Stop).Type } catch {}
    if (-not $t) { try { $s = netsh interface teredo show state 2>$null | Out-String; if ($s -match 'disabled') { $t = 'Disabled' } } catch {} }
    $t
}
function Wait-Teredo([bool]$disabled) {
    for ($i = 0; $i -lt 20; $i++) { if (((Get-TeredoType) -eq 'Disabled') -eq $disabled) { return $true }; Start-Sleep -Milliseconds 250 }
    $false
}
if ($Mode -eq 'Status') {
    'DET|net_teredo|' + $(if ((Get-TeredoType) -eq 'Disabled') {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    netsh interface teredo set state disabled | Out-Null
    if (-not (Wait-Teredo $true)) { Write-Output 'Teredo could not be disabled.'; exit 1 }
    Write-Output 'Teredo IPv6 tunneling disabled (blocking unsolicited inbound)'
} else {
    netsh interface teredo set state default | Out-Null
    if (-not (Wait-Teredo $false)) { Write-Output 'Teredo could not be set back to its default state.'; exit 1 }
    Write-Output 'Teredo restored to default state'
}
exit 0
