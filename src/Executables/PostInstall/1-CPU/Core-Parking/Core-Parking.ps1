param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
function Get-ProcAcIndex([string]$alias) {
    $q = powercfg /qh SCHEME_CURRENT SUB_PROCESSOR $alias 2>$null | Out-String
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
    # the value Windows itself uses for this CPU (hybrid Intel CPUs have their own); 50 only when it cannot be read
    $d = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\0cc5b647-c1df-4637-891a-dec35c318583\DefaultPowerSchemeValues\381b4222-f694-41f0-9685-ff5bb260df2e'
    $ac = if ($null -ne $d.ProvAcSettingIndex) { $d.ProvAcSettingIndex } elseif ($null -ne $d.ACSettingIndex) { $d.ACSettingIndex } else { 50 }
    $dc = if ($null -ne $d.ProvDcSettingIndex) { $d.ProvDcSettingIndex } elseif ($null -ne $d.DCSettingIndex) { $d.DCSettingIndex } else { 50 }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES $ac; powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES $dc; powercfg /setactive SCHEME_CURRENT
    if ($ac -eq 100) { Write-Output 'Nothing to change: Windows itself keeps every core awake on this processor'; exit 2 }
    Write-Output 'Core parking restored (Balanced default)'
}
exit 0
