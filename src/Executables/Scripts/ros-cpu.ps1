# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
# Shared CPU helpers: real clock speed under load, and power settings that are read before they are written.
# Dot-source it to use the functions. Run it with -Report to print one JSON line for the ToolBox (changes nothing).
param([switch]$Report, [int]$Seconds = 6)

$RosProc = '54533251-82be-4824-96c1-47b60b740d00'
$RosBalanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
$RosPlans = @('c5e11f6a-7d94-4a7c-bdd0-f31d5aa6b2c4', 'c5e11f6a-7d94-4a7c-bdd0-f31d5aa6b2c5')
$RosGuidRx = '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
$RosData = Join-Path $env:ProgramData 'ReimaginedOS'

function Get-RosCpu {
    $c = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $name = ([string]$c.Name).Trim()
    $maker = [string]$c.Manufacturer
    $vendor = if ($maker -match 'Intel' -or $name -match 'Intel') { 'intel' } elseif ($maker -match 'AMD' -or $name -match 'AMD|Ryzen|Athlon') { 'amd' } else { 'other' }
    $lap = @(8, 9, 10, 11, 12, 14, 18, 21, 30, 31, 32)
    $types = @((Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue).ChassisTypes)
    $chassis = if (@($types | Where-Object { $_ -in $lap }).Count -gt 0) { 'laptop' } else { 'desktop' }
    [pscustomobject]@{ Name = $name; Vendor = $vendor; Chassis = $chassis; BaseMHz = [int]$c.MaxClockSpeed; Threads = [Environment]::ProcessorCount }
}

function Test-RosVm {
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $pr = Get-CimInstance Win32_ComputerSystemProduct -ErrorAction SilentlyContinue
    $rx = 'Virtual Machine|VirtualBox|VMware|KVM|QEMU|Bochs|Parallels|Virtual Platform|bhyve'
    return ([string]$cs.Model -match $rx) -or ([string]$pr.Name -match $rx) -or ([string]$cs.Manufacturer -match 'VMware|innotek|QEMU|Parallels')
}

function Test-RosOnBattery {
    try { $b = @(Get-CimInstance Win32_Battery -ErrorAction Stop); return ($b.Count -gt 0 -and [int]$b[0].BatteryStatus -eq 1) } catch { return $false }
}

# ---- clocks ---------------------------------------------------------------------------------------------------
# PercentProcessorPerformance is the average clock since the last sample, relative to the base clock: above 100 = turbo.
# (Win32_Processor.CurrentClockSpeed is not used: it usually just repeats the base clock.)
function Initialize-RosLoad {
    if ('RosLoad' -as [type]) { return $true }
    try {
        Add-Type -TypeDefinition @'
using System;
using System.Threading;
public static class RosLoad {
    static volatile bool stop;
    static Thread[] t;
    public static void Start(int n) {
        stop = false; t = new Thread[n];
        for (int i = 0; i < n; i++) {
            t[i] = new Thread(Work); t[i].IsBackground = true; t[i].Priority = ThreadPriority.BelowNormal; t[i].Start();
        }
    }
    static void Work() {
        double x = 1.0001; long y = 1;
        while (!stop) { for (int j = 0; j < 20000; j++) { x = x * 1.0000001 + 0.0000001; y = y * 1103515245 + 12345; } if (x > 1e300) x = 1; }
        GC.KeepAlive(y);
    }
    public static void Stop() { stop = true; if (t != null) foreach (Thread a in t) a.Join(3000); }
}
'@ -ErrorAction Stop
        return $true
    } catch { return $false }
}

function Get-RosMedian([double[]]$v) {
    if (-not $v -or $v.Count -eq 0) { return 0.0 }
    $s = @($v | Sort-Object); $n = $s.Count
    if ($n % 2) { return [double]$s[($n - 1) / 2] }
    return ([double]$s[$n / 2 - 1] + [double]$s[$n / 2]) / 2
}

function Measure-RosLoad([int]$Threads, [int]$Seconds) {
    $perf = New-Object Collections.Generic.List[double]; $top = 0.0; $topMHz = 0; $limit = 100.0; $flags = 0
    [RosLoad]::Start($Threads)
    try {
        Start-Sleep -Milliseconds 1500
        $null = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -ErrorAction SilentlyContinue
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
            Start-Sleep -Milliseconds 600
            $cpus = @(Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '_Total' })
            $busy = @($cpus | Where-Object { [double]$_.PercentProcessorTime -ge 60 -and [double]$_.PercentProcessorPerformance -gt 0 })
            if ($busy.Count -eq 0) { continue }
            $vals = @($busy | ForEach-Object { [double]$_.PercentProcessorPerformance })
            if ($Threads -eq 1) { $perf.Add(($vals | Measure-Object -Maximum).Maximum) } else { $perf.Add(($vals | Measure-Object -Average).Average) }
            foreach ($b in $busy) {
                $p = [double]$b.PercentProcessorPerformance; $mhz = [int]([double]$b.ProcessorFrequency * $p / 100)
                if ($p -gt $top) { $top = $p }
                if ($mhz -gt $topMHz) { $topMHz = $mhz }
                if ([double]$b.PercentPerformanceLimit -gt 0 -and [double]$b.PercentPerformanceLimit -lt $limit) { $limit = [double]$b.PercentPerformanceLimit }
                $flags = $flags -bor [int]$b.PerformanceLimitFlags
            }
        }
    } finally { [RosLoad]::Stop() }
    if ($perf.Count -lt 2) { return $null }
    [pscustomobject]@{ Percent = [math]::Round((Get-RosMedian $perf.ToArray()), 1); PeakPercent = [math]::Round($top, 1); PeakMHz = $topMHz; Limit = $limit; Flags = $flags; Samples = $perf.Count }
}

# $null = the clock could not be measured (broken counters). Callers must treat that as "unknown", never as "fine".
function Measure-RosClock([int]$Seconds = 6) {
    if (-not (Initialize-RosLoad)) { return $null }
    $one = Measure-RosLoad 1 $Seconds
    Start-Sleep -Seconds 1
    $all = Measure-RosLoad ([Environment]::ProcessorCount) $Seconds
    if (-not $one -or -not $all) { return $null }
    [pscustomobject]@{
        single = $one.Percent; all = $all.Percent
        peakMHz = [Math]::Max($one.PeakMHz, $all.PeakMHz); peakPercent = [Math]::Max($one.PeakPercent, $all.PeakPercent)
        limit = [Math]::Min($one.Limit, $all.Limit); limitFlags = ($one.Flags -bor $all.Flags); measuredAt = (Get-Date).ToString('s')
    }
}

function Test-RosTurbo($m) { return ($m -and ([double]$m.single -ge 105 -or [double]$m.all -ge 105)) }

# ok | lost-turbo | slower | no-turbo-before | unknown. "slower" = more than 10 % below the same load before.
function Compare-RosClock($Before, $After) {
    if (-not $Before -or -not $After) { return 'unknown' }
    if (-not (Test-RosTurbo $Before)) { return 'no-turbo-before' }
    foreach ($k in 'single', 'all') { if ([double]$Before.$k -ge 105 -and [double]$After.$k -lt 103) { return 'lost-turbo' } }
    foreach ($k in 'single', 'all') { if ([double]$After.$k -lt [double]$Before.$k * 0.90) { return 'slower' } }
    return 'ok'
}

# A hot CPU can fail the second run by itself: a bad result is measured again after a pause before anyone rolls back.
function Confirm-RosClock($Before, [int]$Seconds = 6) {
    $after = Measure-RosClock $Seconds
    $verdict = Compare-RosClock $Before $after
    if ($verdict -in 'lost-turbo', 'slower', 'unknown') {
        Start-Sleep -Seconds 20
        $after = Measure-RosClock $Seconds
        $verdict = Compare-RosClock $Before $after
    }
    [pscustomobject]@{ After = $after; Verdict = $verdict }
}

# ---- power settings -------------------------------------------------------------------------------------------
function Get-RosActiveScheme { return ([regex]::Match((& powercfg.exe /getactivescheme 2>$null | Out-String), $RosGuidRx)).Value.ToLower() }
# Plans made by ReimaginedOS: the two fixed ids, plus any plan 0.2.0 had to create under a random id (found by name).
function Get-RosOwnPlans {
    $o = @()
    foreach ($l in (& powercfg.exe /list 2>$null)) { $m = [regex]::Match($l, $RosGuidRx); if ($m.Success -and ($m.Value.ToLower() -in $RosPlans -or $l -match 'cr1mix power-plan|cr1mix powerplane')) { $o += $m.Value.ToLower() } }
    return $o
}
function Test-RosOwnPlan([string]$Scheme) { return ($Scheme -in $RosPlans -or $Scheme -in @(Get-RosOwnPlans)) }
function Test-RosScheme([string]$Scheme) { return ((& powercfg.exe /list 2>$null | Out-String) -match [regex]::Escape($Scheme)) }

# /qh also lists hidden settings; /q leaves them out, and 0.2.0 then changed them without a backup.
function Get-RosPower([string]$Scheme, [string]$Guid, [string]$Sub = $RosProc) {
    $q = & powercfg.exe /qh $Scheme $Sub $Guid 2>$null | Out-String
    if ($LASTEXITCODE -ne 0 -or $q -notmatch [regex]::Escape($Guid)) { return $null }
    $h = [regex]::Matches($q.Substring($q.ToLower().LastIndexOf($Guid.ToLower())), '0x([0-9a-fA-F]{8})')
    if ($h.Count -lt 2) { return $null }
    [pscustomobject]@{ ac = [Convert]::ToUInt32($h[$h.Count - 2].Groups[1].Value, 16); dc = [Convert]::ToUInt32($h[$h.Count - 1].Groups[1].Value, 16) }
}

# Returns the value from before the change, or $null when nothing was written because the setting could not be read.
function Set-RosPower([string]$Scheme, [string]$Guid, $Ac, $Dc, [string]$Sub = $RosProc) {
    $was = Get-RosPower $Scheme $Guid $Sub
    if (-not $was) { return $null }
    if ($null -ne $Ac) { & powercfg.exe /setacvalueindex $Scheme $Sub $Guid $Ac 2>&1 | Out-Null }
    if ($null -ne $Dc) { & powercfg.exe /setdcvalueindex $Scheme $Sub $Guid $Dc 2>&1 | Out-Null }
    return $was
}

# What Windows itself uses for this CPU in the Balanced plan: the provisioned value when the CPU has one, else the generic one.
function Get-RosPowerDefault([string]$Guid, [string]$Sub = $RosProc) {
    $k = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$Sub\$Guid\DefaultPowerSchemeValues\$RosBalanced"
    $d = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
    if (-not $d) { return $null }
    $ac = if ($null -ne $d.ProvAcSettingIndex) { $d.ProvAcSettingIndex } else { $d.ACSettingIndex }
    $dc = if ($null -ne $d.ProvDcSettingIndex) { $d.ProvDcSettingIndex } else { $d.DCSettingIndex }
    if ($null -eq $ac -or $null -eq $dc) { return $null }
    [pscustomobject]@{ ac = [uint32]$ac; dc = [uint32]$dc }
}

# Remembers the plan the PC had before ReimaginedOS, once. 0.2.0 overwrote its copy on every run.
function Save-RosOriginalScheme {
    $dir = Join-Path $RosData 'PowerPlans\backup'
    New-Item -ItemType Directory -Force -Path $dir -ErrorAction SilentlyContinue | Out-Null
    $json = Join-Path $dir 'original-scheme.json'
    $cur = Get-RosActiveScheme
    if (-not $cur -or (Test-RosOwnPlan $cur)) { return }
    if (-not (Test-Path -LiteralPath $json)) {
        [pscustomobject]@{ scheme = $cur; savedAt = (Get-Date).ToString('s') } | ConvertTo-Json | Out-File -LiteralPath $json -Encoding ascii
    }
    $pow = Join-Path $dir 'active-before.pow'
    if (-not (Test-Path -LiteralPath $pow)) { & powercfg.exe /export $pow $cur 2>&1 | Out-Null }
}

function Get-RosOriginalScheme {
    try {
        $s = [string](Get-Content -LiteralPath (Join-Path $RosData 'PowerPlans\backup\original-scheme.json') -Raw -ErrorAction Stop | ConvertFrom-Json).scheme
        if ($s -and -not (Test-RosOwnPlan $s) -and (Test-RosScheme $s)) { return $s.ToLower() }
    } catch {}
    if (Test-RosScheme $RosBalanced) { return $RosBalanced }
    return $null
}

function Save-RosClockResult([string]$Stage, $Before, $After, [string]$Verdict, [string]$Action) {
    New-Item -ItemType Directory -Force -Path $RosData -ErrorAction SilentlyContinue | Out-Null
    [pscustomobject]@{ stage = $Stage; at = (Get-Date).ToString('s'); cpu = (Get-RosCpu).Name; before = $Before; after = $After; verdict = $Verdict; action = $Action } |
        ConvertTo-Json -Depth 4 | Out-File -LiteralPath (Join-Path $RosData 'clock-check.json') -Encoding ascii -Force
}

# Settings that can hold a CPU at its base clock, read from the active plan. Empty list = none found.
function Get-RosClockCaps {
    $s = Get-RosActiveScheme; $out = @()
    $v = Get-RosPower $s 'be337238-0d82-4146-a960-4f3749d470c7'; if ($v -and $v.ac -eq 0) { $out += 'Boost is turned off in the active power plan' }
    $v = Get-RosPower $s 'bc5038f7-23e0-4960-96da-33abaf5935ec'; if ($v -and $v.ac -lt 100) { $out += "Maximum processor state is $($v.ac) % in the active power plan" }
    foreach ($g in '75b0ae3f-bce0-45a7-8c89-c9611c25e100', '75b0ae3f-bce0-45a7-8c89-c9611c25e101') { $v = Get-RosPower $s $g; if ($v -and $v.ac -gt 0) { $out += "The active power plan caps the clock at $($v.ac) MHz" } }
    if (Get-Process -Name 'ThrottleStop' -ErrorAction SilentlyContinue) { $out += 'ThrottleStop is running and controls the clock itself' }
    if (Test-RosOnBattery) { $out += 'The PC is running on battery' }
    foreach ($z in @(Get-CimInstance Win32_PerfFormattedData_Counters_ThermalZoneInformation -ErrorAction SilentlyContinue)) { if ([int]$z.PercentPassiveLimit -gt 0 -and [int]$z.PercentPassiveLimit -lt 100) { $out += "Windows reports thermal throttling ($($z.PercentPassiveLimit) % limit)"; break } }
    try { $e = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Processor-Power'; Id = 37; StartTime = (Get-Date).AddDays(-2) } -MaxEvents 1 -ErrorAction Stop); if ($e.Count) { $out += 'The firmware limited the processor speed in the last two days (event 37)' } } catch {}
    return ($out | Select-Object -Unique)
}

if ($Report) {
    $ErrorActionPreference = 'SilentlyContinue'
    $cpu = Get-RosCpu; $m = Measure-RosClock $Seconds; $sch = Get-RosActiveScheme
    $plan = [regex]::Match((& powercfg.exe /getactivescheme | Out-String), '\((.+)\)').Groups[1].Value
    [ordered]@{
        cpu = $cpu.Name; vendor = $cpu.Vendor; baseMHz = $cpu.BaseMHz; vm = [bool](Test-RosVm); measured = [bool]$m
        single = $m.single; all = $m.all; peakMHz = $m.peakMHz; limit = $m.limit; turbo = $(if ($m) { [bool](Test-RosTurbo $m) } else { $null })
        plan = $plan; ownPlan = [bool](Test-RosOwnPlan $sch); ownPlanVersion = [string](Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\ReimaginedOS\State' -Name 'power-plan' -ErrorAction SilentlyContinue).'power-plan'; caps = @(Get-RosClockCaps)
    } | ConvertTo-Json -Depth 3 -Compress
    exit 0
}
