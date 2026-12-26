# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
# Repairs a PC whose processor stays at its base clock after 0.2.0 tuning: puts the earlier power plan (or Balanced) back,
# returns every processor setting 0.2.0 changed to the Windows default for this CPU, and turns Intel's Dynamic Tuning
# device back on. -Auto (playbook) only acts on an Intel PC with leftovers of 0.2.0. Everything is saved first.
param([switch]$Auto, [switch]$Force, [switch]$NoMeasure)
$ErrorActionPreference = 'SilentlyContinue'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$lib = @((Join-Path $PSScriptRoot 'ros-cpu.ps1'), (Join-Path $env:ProgramData 'ReimaginedOS\Scripts\ros-cpu.ps1')) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $lib) { Write-Output 'ros-cpu.ps1 is missing - nothing was changed.'; exit 1 }
. $lib
$cpu = Get-RosCpu
$own = @(Get-RosOwnPlans)
$state = 'HKLM:\SOFTWARE\ReimaginedOS\State'
$current = [string](Get-ItemProperty -LiteralPath $state -Name 'power-plan' -ErrorAction SilentlyContinue).'power-plan'
$atFile = Join-Path $RosData 'autotune-backup.json'
if ($Auto) {
    if ($cpu.Vendor -ne 'intel') { Write-Output 'power plan repair: only needed on Intel - skipped'; exit 0 }
    if ($current -like '0.3*' -or ($own.Count -eq 0 -and -not (Test-Path -LiteralPath $atFile))) { Write-Output 'power plan repair: no 0.2.0 power tuning found'; exit 0 }
}
$bkDir = Join-Path $RosData 'PowerPlans\backup'
New-Item -ItemType Directory -Force -Path $bkDir | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$saved = New-Object Collections.Generic.List[object]

$target = Get-RosOriginalScheme
if (-not $target) {
    # Balanced and the earlier plan are both gone: the plan 0.2.0 exported before its first run is the last copy
    $pow = Join-Path $bkDir 'active-before.pow'
    if ((Test-Path -LiteralPath $pow) -and ([Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($pow)) -notmatch 'cr1mix')) {
        $target = [guid]::NewGuid().ToString()
        & powercfg.exe /import $pow $target 2>&1 | Out-Null
        if (-not (Test-RosScheme $target)) { $target = $null }
    }
}
if (-not $target) { Write-Output 'No earlier power plan and no Balanced plan on this PC. In an administrator terminal, "powercfg /restoredefaultschemes" brings the Windows plans back (it deletes custom ones). Nothing was changed.'; exit 1 }

foreach ($g in $own) { & powercfg.exe /export (Join-Path $bkDir ("repair-$stamp-$g.pow")) $g 2>&1 | Out-Null }

# values the 0.2.0 auto-tune saved, for the plan it saved them from
$handled = @{}
if (Test-Path -LiteralPath $atFile) {
    try {
        $at = Get-Content -LiteralPath $atFile -Raw | ConvertFrom-Json
        if ([string]$at.scheme -and -not (Test-RosOwnPlan ([string]$at.scheme).ToLower())) {
            foreach ($s in @($at.settings)) { $was = Set-RosPower $at.scheme $s.guid $s.ac $s.dc; if ($was) { $handled["$($at.scheme)/$($s.guid)".ToLower()] = $true; $saved.Add([pscustomobject]@{ scheme = $at.scheme; guid = $s.guid; ac = $was.ac; dc = $was.dc }) } }
        }
        Move-Item -LiteralPath $atFile -Destination (Join-Path $bkDir "autotune-backup-$stamp.json") -Force
    } catch {}
}

# The plan that becomes active: only the settings that can hold back the clock, and only where they differ from what
# Windows uses for this CPU. 0.2.0 could write these to the user's own plan without a backup.
$check = @('0cc5b647-c1df-4637-891a-dec35c318583', 'ea062031-0e34-4ff1-9b6d-eb1059334028', 'bc5038f7-23e0-4960-96da-33abaf5935ec', '893dee8e-2bef-41e0-89c6-b55d0929964c',
    '36687f9e-e3a5-4dbf-b1dc-15eb381c6863', '36687f9e-e3a5-4dbf-b1dc-15eb381c6864', 'be337238-0d82-4146-a960-4f3749d470c7', '5d76a2ca-e8c0-402f-a133-2158492d58ad',
    '8baa4a8a-14c6-4451-8e8b-14bdbd197537', 'cfeda3d0-7697-4566-a922-a9086cd49dfa', '75b0ae3f-bce0-45a7-8c89-c9611c25e100', '75b0ae3f-bce0-45a7-8c89-c9611c25e101')
if ($target -eq $RosBalanced) {
    foreach ($g in $check) {
        if ($handled["$target/$g"]) { continue }
        $now = Get-RosPower $target $g; $def = Get-RosPowerDefault $g
        if (-not $now -or -not $def -or ($now.ac -eq $def.ac -and $now.dc -eq $def.dc)) { continue }
        if (Set-RosPower $target $g $def.ac $def.dc) { $saved.Add([pscustomobject]@{ scheme = $target; guid = $g; ac = $now.ac; dc = $now.dc }); Write-Output "Balanced plan: $g back to the Windows default ($($now.ac) -> $($def.ac))" }
    }
}
if ($saved.Count) { $saved | ConvertTo-Json -Depth 3 | Out-File -LiteralPath (Join-Path $bkDir "repair-$stamp-values.json") -Encoding ascii }

& powercfg.exe /setactive $target 2>&1 | Out-Null
if ((Get-RosActiveScheme) -ne $target) { Write-Output 'The earlier power plan could not be activated. The old plan was left in place.'; exit 1 }
foreach ($g in $own) { & powercfg.exe /delete $g 2>&1 | Out-Null }
Write-Output "Power plan $target is active; $($own.Count) older ReimaginedOS plan(s) removed (copies in $bkDir)"

# 0.2.0 disabled devices by their generic Windows name. Intel's Dynamic Tuning (DPTF/IPF) has exactly that name until its driver is installed.
$names = 'PCI Data Acquisition and Signal Processing Controller', 'PCI standard RAM Controller', 'Intel(R) Platform Monitoring Technology Device'
$ids = @()
try { $ids += @(Get-Content -LiteralPath 'C:\ReimaginedOS-ServiceBackup\pnp-snapshot.json' -Raw -ErrorAction Stop | ConvertFrom-Json | ForEach-Object { $_ } | Where-Object { $_.FriendlyName -in $names } | ForEach-Object { $_.InstanceId }) } catch {}
foreach ($d in @(Get-PnpDevice -PresentOnly | Where-Object { [string]$_.Problem -match 'DISABLED$' -and ($_.FriendlyName -in $names -or $_.InstanceId -in $ids -or $_.FriendlyName -match 'Dynamic Tuning|Dynamic Platform|Innovation Platform') })) {
    $d | Enable-PnpDevice -Confirm:$false
    Write-Output "device turned back on: $($d.FriendlyName)"
}
# ThrottleStop from older versions controls the clock itself and its driver blocks kernel anticheats
$ts = Join-Path $env:ProgramFiles 'ReimaginedOS\ThrottleStop'
if (Test-Path -LiteralPath $ts) {
    foreach ($n in 'ReimaginedOS\ThrottleStop', 'ThrottleStop') { & schtasks.exe /delete /tn $n /f 2>&1 | Out-Null }
    Get-Process -Name 'ThrottleStop' | Where-Object { $_.Path -like "$ts\*" } | Stop-Process -Force
    Start-Sleep -Seconds 1
    Get-ChildItem -LiteralPath $ts -Filter '*.ini' | Copy-Item -Destination $bkDir -Force
    Remove-Item -LiteralPath $ts -Recurse -Force
    Write-Output 'ThrottleStop from an older version removed (its settings file was saved)'
}
# P/E-core scheduling overrides from 0.2.0: Windows' own scheduler and Intel Thread Director take over again
$k = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Kernel'; $old = @{ DynamicHeteroCpuPolicyMask = 3; DefaultDynamicHeteroCpuPolicy = 3; DynamicHeteroCpuPolicyImportant = 1; DynamicHeteroCpuPolicyImportantShort = 1; DynamicHeteroCpuPolicyImportantPriority = 8 }
foreach ($n in $old.Keys) { if ((Get-ItemProperty -LiteralPath $k -Name $n -ErrorAction SilentlyContinue).$n -eq $old[$n]) { Remove-ItemProperty -LiteralPath $k -Name $n -Force } }
Remove-ItemProperty -LiteralPath $state -Name 'power-plan' -ErrorAction SilentlyContinue

if ($NoMeasure -or (Test-RosVm)) { exit 0 }
Start-Sleep -Seconds 3
$m = Measure-RosClock
if (-not $m) { Save-RosClockResult 'repair' $null $null 'unknown' 'repaired'; Write-Output 'Repaired, but the clock could not be measured. Restart and use the clock check in the ToolBox.'; exit 0 }
if (Test-RosTurbo $m) { Save-RosClockResult 'repair' $null $m 'ok' 'repaired'; Write-Output "Turbo works: $($m.peakMHz) MHz peak ($($m.single) % of base on one core, $($m.all) % on all cores)" }
else { Save-RosClockResult 'repair' $null $m 'no-turbo' 'repaired'; Write-Output "Still no turbo ($($m.single) % on one core, $($m.all) % on all cores). Restart and check again. If it stays like this, look at the BIOS (Intel Turbo Boost, Speed Shift, power limits) and at cooling." }
exit 0
