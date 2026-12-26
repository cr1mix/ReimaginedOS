param([ValidateSet('Light','Balanced','Extreme','Baremetal')][string]$Tier = 'Balanced')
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
    Baremetal = @(Get-BatSet 'Baremetal.bat')
}
# what Baremetal turns off on top, and two services 0.2.0's Extreme turned off although others need them
$bare = @()
try { $bare = @(& (Join-Path $here 'Baremetal-Services.ps1') -Action List) } catch {}
$all = @($sets.Light + $sets.Balanced + $sets.Extreme + $sets.Baremetal + $bare + @('bowser', 'SstpSvc') | Select-Object -Unique)
$mine = @($sets[$Tier])
$defs = @{}
try {
    $bk = 'C:\ReimaginedOS-ServiceBackup\windows-default-services.reg'
    # baremetal-before.reg only fills in what the Windows defaults do not list (ToolBox used without the playbook)
    foreach ($bk in @('C:\ReimaginedOS-ServiceBackup\baremetal-before.reg', $bk)) {
        if (-not (Test-Path -LiteralPath $bk)) { continue }
        $cur = ''
        Get-Content -LiteralPath $bk -ErrorAction Stop | ForEach-Object {
            if ($_ -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]]+)\]') { $cur = $Matches[1] }
            elseif ($_ -match '"Start"=dword:([0-9a-fA-F]+)' -and $cur -ne '') { $defs[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = '' }
        }
    }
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
            try { Set-ItemProperty -LiteralPath $k -Name Start -Value $defs[$n] -Type DWord -Force -ErrorAction Stop }
            catch { & sc.exe config $n start= (@('boot', 'system', 'auto', 'demand', 'disabled')[$defs[$n]]) 2>&1 | Out-Null }   # protected keys such as DPS
            if ((Get-ItemProperty -LiteralPath $k -Name Start).Start -eq $defs[$n]) { $reset++ }
        }
    } catch {}
}
exit 0