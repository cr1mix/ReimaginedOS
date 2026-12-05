param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$classKey = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
$chillKey = 'HKLM:\SYSTEM\CurrentControlSet\Services\amdwddmg'
$snapFile = 'C:\ReimaginedOS-ServiceBackup\amd-gpu-snapshot.json'
$values = [ordered]@{
    'DisableDynamicPstate'      = 1
    'DisableDrmdmaPowerGating'  = 1
    'EnableULPS'                = 0
    'PP_Force3DPerformanceMode' = 1
    'KMD_RadeonBoostEnabled'    = 0
}
function Norm([string]$p) { $p -replace '^Microsoft\.PowerShell\.Core\\Registry::', 'Registry::' -replace '^HKLM:\\', 'Registry::HKEY_LOCAL_MACHINE\' }
$targets = @()
foreach ($sub in (Get-ChildItem $classKey -ErrorAction SilentlyContinue)) {
    if ($sub.PSChildName -notmatch '^\d{4,5}$') { continue }
    $desc = '' + (Get-ItemProperty $sub.PSPath -ErrorAction SilentlyContinue).DriverDesc
    if ($desc -match 'Radeon|AMD All-in-1|AMD FirePro|AMD Instinct' -and $desc -notmatch 'Microsoft Basic Display|BasicDisplay') { $targets += (Norm $sub.PSPath) }
}

if ($Mode -eq 'Status') {
    $on = $targets.Count -gt 0
    foreach ($t in $targets) {
        $p = Get-ItemProperty -LiteralPath $t -ErrorAction SilentlyContinue
        if ($p.DisableDynamicPstate -ne 1 -or $p.PP_Force3DPerformanceMode -ne 1) { $on = $false }
    }
    'DET|gpu_amd|' + $(if ($on) { 'on' } else { 'off' })
    exit 0
}

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Output 'Administrator rights are required.'; exit 1 }
if ($targets.Count -eq 0) { Write-Output 'No AMD Radeon adapter found, nothing to change'; exit 0 }

if ($Mode -eq 'On') {
    $lap = $false
    try {
        $ch = (Get-CimInstance Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes
        if ($ch -match '^(8|9|10|11|12|14|18|21|30|31|32)$') { $lap = $true }
    } catch {}
    if ($lap) { Write-Output 'Laptop detected: skipped (keeping the GPU out of low-power states only costs battery and heat)'; exit 0 }
    New-Item -ItemType Directory -Force -Path (Split-Path $snapFile) | Out-Null
    $snap = @()
    if (Test-Path -LiteralPath $snapFile) { try { $snap = @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json) } catch { $snap = @() } }
    $known = @{}; foreach ($e in $snap) { $known[$e.Path + '|' + $e.Name] = $true }
    $pairs = @(); foreach ($t in $targets) { foreach ($n in $values.Keys) { $pairs += ,@($t, $n) } }
    $pairs += ,@((Norm $chillKey), 'ChillEnabled')
    $added = $false
    foreach ($pr in $pairs) {
        if ($known.ContainsKey($pr[0] + '|' + $pr[1])) { continue }
        $before = $null
        try { $before = (Get-ItemProperty -LiteralPath $pr[0] -Name $pr[1] -ErrorAction Stop).($pr[1]) } catch { $before = $null }
        $snap += [pscustomobject]@{ Path = $pr[0]; Name = $pr[1]; Before = $before }
        $added = $true
    }
    if ($added) { try { ConvertTo-Json -InputObject @($snap) -Depth 3 | Out-File -LiteralPath $snapFile -Encoding ascii -Force } catch {} }
    foreach ($t in $targets) {
        foreach ($n in $values.Keys) { New-ItemProperty -LiteralPath $t -Name $n -Value $values[$n] -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null }
    }
    New-ItemProperty -Path $chillKey -Name 'ChillEnabled' -Value 0 -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null
    Write-Output ('AMD driver tuned for desktop gaming, original values saved (reboot to apply): ' + $targets.Count + ' adapter(s)')
} else {
    $restored = 0
    if (Test-Path -LiteralPath $snapFile) {
        try {
            foreach ($e in @(Get-Content -LiteralPath $snapFile -Raw | ConvertFrom-Json)) {
                if (-not $e.Path -or -not (Test-Path -LiteralPath $e.Path)) { continue }
                if ($null -eq $e.Before) { Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name -Force -ErrorAction SilentlyContinue }
                else { Set-ItemProperty -LiteralPath $e.Path -Name $e.Name -Value ([int]$e.Before) -Type DWord -Force -ErrorAction SilentlyContinue }
                $restored++
            }
        } catch {}
    }
    if ($restored -eq 0) {
        foreach ($t in $targets) { foreach ($n in $values.Keys) { Remove-ItemProperty -LiteralPath $t -Name $n -Force -ErrorAction SilentlyContinue } }
        Remove-ItemProperty -Path $chillKey -Name 'ChillEnabled' -Force -ErrorAction SilentlyContinue
    }
    Write-Output 'AMD driver values restored (driver default, reboot to apply)'
}
exit 0
