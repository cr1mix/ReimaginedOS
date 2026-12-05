param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
function Get-ProcAcIndex([string]$alias) {
    $q = powercfg /q SCHEME_CURRENT SUB_PROCESSOR $alias 2>$null | Out-String
    $h = [regex]::Matches($q, '0x([0-9a-fA-F]{8})')
    if ($h.Count -lt 2) { return $null }
    [Convert]::ToInt32($h[$h.Count - 2].Groups[1].Value, 16)
}
if ($Mode -eq 'Status') {
    $v = Get-ProcAcIndex 'CPMINCORES'; 'DET|cpu_park|' + $(if ($null -eq $v) {'unknown'} elseif ($v -eq 100) {'on'} else {'off'})
    exit 0
}
if ($Mode -eq 'On') {
    $cpuName = [string](Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name
    if ($cpuName -match '\b(7900|7950|9900|9950)X3D') {
        Write-Output ("Not applied: $($cpuName.Trim()) needs core parking for the 3D V-Cache driver (games would lose the cache CCD)")
        exit 2
    }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100; powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100; powercfg /setactive SCHEME_CURRENT; Write-Output 'Core parking disabled (min cores 100%)'
} else {
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 50; powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 50; powercfg /setactive SCHEME_CURRENT; Write-Output 'Core parking restored (Balanced default)'
}
exit 0
