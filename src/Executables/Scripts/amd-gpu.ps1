$ErrorActionPreference = 'SilentlyContinue'
$dir = "$env:ProgramData\ReimaginedOS"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

try {
    $ch = (Get-CimInstance Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes
    if ($ch -match '^(8|9|10|11|12|14|18|21|30|31|32)$') { exit 0 }
    if (Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue) { exit 0 }
} catch {}
$classKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
$targets = @()
foreach ($sub in (Get-ChildItem $classKey -ErrorAction SilentlyContinue)) {
    if ($sub.PSChildName -notmatch '^\d{4,5}$') { continue }
    $p = Get-ItemProperty $sub.PSPath -ErrorAction SilentlyContinue
    $desc = '' + $p.DriverDesc
    if ($desc -match 'Radeon|AMD All-in-1|AMD FirePro|AMD Instinct') {
        if ($desc -match 'Microsoft Basic Display|BasicDisplay') { continue }
        $targets += $sub.PSPath
    }
}

if ($targets.Count -eq 0) {
    exit 0
}

$values = [ordered]@{
    'DisableDynamicPstate'      = 1
    'DisableDrmdmaPowerGating'  = 1
    'EnableULPS'                = 0
    'PP_Force3DPerformanceMode' = 1
    'KMD_RadeonBoostEnabled'    = 0
}
$chillKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\amdwddmg'

$snapFile = 'C:\ReimaginedOS-ServiceBackup\amd-gpu-snapshot.json'
New-Item -ItemType Directory -Force -Path (Split-Path $snapFile) | Out-Null
$snap = @()
if (Test-Path -LiteralPath $snapFile) { try { $snap = @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json) } catch { $snap = @() } }
$known = @{}; foreach ($e in $snap) { $known[$e.Path + '|' + $e.Name] = $true }
$pairs = @(); foreach ($t in $targets) { foreach ($n in $values.Keys) { $pairs += ,@($t, $n) } }
$pairs += ,@($chillKey, 'ChillEnabled')
$added = $false
foreach ($pr in $pairs) {
    $path = ([string]$pr[0]) -replace '^Microsoft\.PowerShell\.Core\\Registry::', 'Registry::' -replace '^HKLM:\\', 'Registry::HKEY_LOCAL_MACHINE\'
    if ($known.ContainsKey($path + '|' + $pr[1])) { continue }
    $before = $null
    try { $before = (Get-ItemProperty -LiteralPath $path -Name $pr[1] -ErrorAction Stop).($pr[1]) } catch { $before = $null }
    $snap += [pscustomobject]@{ Path = $path; Name = $pr[1]; Before = $before }
    $added = $true
}
if ($added) { try { ConvertTo-Json -InputObject @($snap) -Depth 3 | Out-File -LiteralPath $snapFile -Encoding ascii -Force } catch {} }

foreach ($t in $targets) {
    foreach ($n in $values.Keys) {
        try { New-ItemProperty -Path $t -Name $n -Value $values[$n] -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null } catch {}
    }
}

try {
    New-ItemProperty -Path $chillKey -Name 'ChillEnabled' -Value 0 -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null
} catch {}

exit 0
