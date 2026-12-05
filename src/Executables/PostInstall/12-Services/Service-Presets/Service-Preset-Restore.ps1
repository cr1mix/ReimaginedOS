param([ValidateSet('Light','Balanced','Extreme')][string]$Tier = 'Balanced')
$ErrorActionPreference = 'SilentlyContinue'
$here = Split-Path -Parent $PSCommandPath
function Get-BatSet([string]$bat) {
    $s = @()
    try {
        Get-Content -LiteralPath (Join-Path $here $bat) -ErrorAction Stop | ForEach-Object {
            if ($_ -match 'sc\.exe\s+config\s+(\S+)\s+start=') { $s += $Matches[1].Trim() }
        }
    } catch {}
    return ($s | Select-Object -Unique)
}
$sets = @{
    Light = @(Get-BatSet 'Light.bat')
    Balanced = @(Get-BatSet 'Balanced.bat')
    Extreme = @(Get-BatSet 'Extreme.bat')
}
$all = @($sets.Light + $sets.Balanced + $sets.Extreme | Select-Object -Unique)
$mine = @($sets[$Tier])
$defs = @{}
try {
    $bk = 'C:\ReimaginedOS-ServiceBackup\windows-default-services.reg'
    if (Test-Path -LiteralPath $bk) {
        $cur = ''
        Get-Content -LiteralPath $bk -ErrorAction Stop | ForEach-Object {
            if ($_ -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]]+)\]') { $cur = $Matches[1] }
            elseif ($_ -match '"Start"=dword:([0-9a-fA-F]+)' -and $cur -ne '') { $defs[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = '' }
        }
    } else {}
} catch {}
$reset = 0
foreach ($n in $all) {
    if ($mine -contains $n) { continue }
    if (-not $defs.ContainsKey($n)) { continue }
    try {
        $k = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $n
        if (-not (Test-Path -LiteralPath $k)) { continue }
        $cur = (Get-ItemProperty -LiteralPath $k -Name Start -ErrorAction Stop).Start
        if ($cur -ne $defs[$n]) {
            Set-ItemProperty -LiteralPath $k -Name Start -Value $defs[$n] -Type DWord -Force -ErrorAction Stop
            $reset++
        }
    } catch {}
}
exit 0