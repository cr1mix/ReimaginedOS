param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
# Disabled is 0, so compare the text and never the bare value
function Get-ReserveState { try { [string](Get-WindowsReservedStorageState -ErrorAction Stop).ReservedStorageState } catch { '' } }
if ($Mode -eq 'Status') {
    $s = Get-ReserveState; 'DET|sys_reserved|' + $(if($s -eq 'Disabled'){'on'}else{'off'})
    exit 0
}
# Windows refuses while an update uses the reserved storage: say so instead of reporting success
$want = $(if ($Mode -eq 'On') { 'Disabled' } else { 'Enabled' })
$o = (DISM.exe /Online /English /Set-ReservedStorageState /State:$want 2>&1 | Out-String)
$now = Get-ReserveState
if ($now -and $now -ne $want) {
    if ($o -match '0x800f0975|in use') { Write-Output 'Not changed: Windows is using the reserved storage for an update. Finish the updates, restart and try again.' }
    else { Write-Output ('Windows did not change reserved storage: ' + (($o -split "`r?`n" | Where-Object { $_ -match 'Error|not ' } | Select-Object -First 1))) }
    exit 1
}
if ($Mode -eq 'On') { Write-Output 'Reserved storage disabled (frees ~7 GB)' } else { Write-Output 'Reserved storage enabled (Windows default)' }
exit 0
