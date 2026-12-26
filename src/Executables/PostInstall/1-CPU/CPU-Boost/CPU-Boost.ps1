param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
function Get-ProcAcIndex([string]$alias) {
    $q = powercfg /qh SCHEME_CURRENT SUB_PROCESSOR $alias 2>$null | Out-String
    $h = [regex]::Matches($q, '0x([0-9a-fA-F]{8})')
    if ($h.Count -lt 2) { return $null }
    [Convert]::ToInt32($h[$h.Count - 2].Groups[1].Value, 16)
}
if ($Mode -eq 'Status') {
    $v = Get-ProcAcIndex 'PERFBOOSTMODE'; 'DET|cpu_boost|' + $(if ($null -eq $v) {'unknown'} elseif ($v -eq 2) {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 2; powercfg /setactive SCHEME_CURRENT; Write-Output 'Boost mode: Aggressive (CPU reaches max boost immediately)'
} else {
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 1; powercfg /setactive SCHEME_CURRENT; Write-Output 'Boost mode: Enabled (balanced)'
}
exit 0
