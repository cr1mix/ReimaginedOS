# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
param(
    [switch]$Silent,
    [switch]$UndervoltOnly,
    [switch]$DryRun,
    [switch]$IntelUndervolt,
    [int]$Curve = 10
)
$Curve = [Math]::Max(0, [Math]::Min($Curve, 15))

$ErrorActionPreference = 'SilentlyContinue'
$dir = "$env:ProgramData\ReimaginedOS"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$subP = '54533251-82be-4824-96c1-47b60b740d00'
$decisions = New-Object System.Collections.Generic.List[string]
function Note([string]$m) { [void]$decisions.Add($m) }
$lib = Join-Path $PSScriptRoot 'ros-cpu.ps1'
if (-not (Test-Path -LiteralPath $lib)) { Write-Output 'autotune skipped: ros-cpu.ps1 is missing'; exit 0 }
. $lib

$vmcs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
$vmcsp = Get-CimInstance -ClassName Win32_ComputerSystemProduct -ErrorAction SilentlyContinue
$vmModelHit = ([string]$vmcs.Model -match 'Virtual Machine|VirtualBox|VMware|KVM|QEMU|Bochs|Parallels|Virtual Platform|bhyve')
$vmProdHit = ([string]$vmcsp.Name -match 'VirtualBox|VMware|KVM|QEMU|Bochs|Parallels|Virtual Platform|Xen|Virtual Machine')
$vmVendHit = ([string]$vmcs.Manufacturer -match 'VMware|innotek|QEMU|Parallels')
if (([string]$vmcs.Manufacturer -match 'Microsoft Corporation|Xen') -and ($vmModelHit -or $vmProdHit)) { $vmVendHit = $true }
$vmHit = $vmModelHit -or $vmProdHit -or $vmVendHit
if ($vmHit) {
    Write-Output 'VM detected - hardware autotune skipped'
    exit 0
}

$onAc = $true
try {
    $batt = @(Get-CimInstance -ClassName Win32_Battery -ErrorAction Stop)
    if ($batt.Count -gt 0 -and [int]$batt[0].BatteryStatus -eq 1) { $onAc = $false }
} catch {}
if ((-not $onAc) -and (-not $UndervoltOnly) -and (-not $DryRun)) {
    Write-Output 'on battery - autotune skipped (replug AC to run)'
    exit 0
}

$cpuNow = ([string](Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1).Name).Trim()
$mj = Join-Path $dir 'machine.json'
function Read-Machine { if (Test-Path $mj) { try { return (Get-Content $mj -Raw | ConvertFrom-Json) } catch {} }; return $null }
$machine = Read-Machine
if ($machine -and [string]$machine.cpu.name -and ([string]$machine.cpu.name).Trim() -ne $cpuNow) {
    Note ("CPU changed since the last detection ({0} -> {1}): detected again" -f ([string]$machine.cpu.name).Trim(), $cpuNow)
    Remove-Item -LiteralPath $mj -Force -ErrorAction SilentlyContinue
    $machine = $null
}
if (-not $machine) {
    $bd = Join-Path $PSScriptRoot 'benchmark-detect.ps1'
    if (Test-Path $bd) { & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $bd | Out-Null }
    $machine = Read-Machine
}
if (-not $machine -and -not $UndervoltOnly) {
    Write-Output 'autotune skipped: hardware detection (machine.json) unavailable'
    exit 0
}
$vendor = [string]$machine.cpu.vendor
$threads = [int]$machine.cpu.threads
if ($threads -lt 1) { $threads = [Environment]::ProcessorCount }
if (-not $vendor -or $vendor -eq 'unknown') {
    if ($cpuNow -match 'AMD|Ryzen|Athlon') { $vendor = 'amd' } else { $vendor = 'intel' }
}
$chassis = [string]$machine.chassis
if ($chassis -ne 'laptop') { $chassis = 'desktop' }
$x3dDual = $cpuNow -match '\b(7900|7950|9900|9950)X3D'
Note ("detected: {0} ({1}, {2} threads), {3}, profile {4}" -f $cpuNow, $vendor, $threads, $chassis, [string]$machine.profile)

# reads hidden settings too; $null = cannot be read, and then it is not written either
function Get-PowerIndex([string]$guid) { return (Get-RosPower $scheme $guid) }
$scheme = Get-RosActiveScheme

$comp = $null
if (-not $DryRun) {
    $lhmDir = Join-Path $dir 'lhm'
    $lhmZip = Join-Path $lhmDir 'lhm.zip'
    New-Item -ItemType Directory -Force -Path $lhmDir | Out-Null
    if (-not (Test-Path $lhmZip) -or (Get-Item $lhmZip -ErrorAction SilentlyContinue).Length -lt 1048576) {
        Remove-Item -LiteralPath $lhmZip -Force -ErrorAction SilentlyContinue
        $lhmOk = $false
        for ($i = 1; $i -le 3 -and -not $lhmOk; $i++) {
            try {
                Invoke-WebRequest -Uri 'https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/latest/download/LibreHardwareMonitor.zip' -OutFile $lhmZip -UseBasicParsing -TimeoutSec 120
                if ((Get-Item $lhmZip -ErrorAction Stop).Length -ge 1048576) { $lhmOk = $true }
                else { Start-Sleep -Seconds (10 * $i) }
            } catch {
                if ($i -lt 3) { Start-Sleep -Seconds (10 * $i) }
            }
        }
        if (-not $lhmOk) { Remove-Item -LiteralPath $lhmZip -Force -ErrorAction SilentlyContinue }
    }
    if (Test-Path $lhmZip) {
        try { Expand-Archive -LiteralPath $lhmZip -DestinationPath $lhmDir -Force } catch {}
    }
    $lhmDll = Get-ChildItem $lhmDir -Filter 'LibreHardwareMonitorLib.dll' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($lhmDll) {
        try {
            Add-Type -LiteralPath $lhmDll.FullName
            $comp = New-Object LibreHardwareMonitor.Hardware.Computer
            $comp.IsCpuEnabled = $true
            $comp.IsGpuEnabled = $true
            $comp.IsStorageEnabled = $false
            $comp.Open()
        } catch { $comp = $null }
    }
    if (-not $comp) { Note 'temperature sensors unavailable (LibreHardwareMonitor could not load): only the clock check guards this run' }
}

function Get-MaxTemps {
    if (-not $comp) { return [pscustomobject]@{ Cpu = 0.0; Gpu = 0.0 } }
    $cpu = 0.0
    $gpu = 0.0
    foreach ($hw in $comp.Hardware) {
        $hw.Update()
        $isCpu = ($hw.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::Cpu)
        $isGpu = ($hw.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::GpuNvidia -or $hw.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::GpuAmd -or $hw.HardwareType -eq [LibreHardwareMonitor.Hardware.HardwareType]::GpuIntel)
        foreach ($s in $hw.Sensors) {
            if ($s.SensorType -ne [LibreHardwareMonitor.Hardware.SensorType]::Temperature) { continue }
            if (-not $s.Value) { continue }
            $v = [double]$s.Value
            if ($isCpu -and $s.Name -match 'Package|Core|Tctl|Tdie|CCD' -and $v -gt $cpu) { $cpu = $v }
            elseif ($isGpu -and $s.Name -match 'Core|GPU' -and $v -gt $gpu) { $gpu = $v }
        }
    }
    [pscustomobject]@{ Cpu = [math]::Round($cpu, 1); Gpu = [math]::Round($gpu, 1) }
}

function Get-IdleTemp([int]$seconds) {
    if (-not $comp) { return 0.0 }
    $sum = 0.0; $n = 0
    for ($i = 0; $i -lt $seconds; $i++) { Start-Sleep -Seconds 1; $t = (Get-MaxTemps).Cpu; if ($t -gt 0) { $sum += $t; $n++ } }
    if ($n -eq 0) { return 0.0 }
    [math]::Round($sum / $n, 1)
}

try {
    Add-Type -TypeDefinition @'
using System;
using System.Threading;
using System.Threading.Tasks;
public static class ROBurn {
    public static Task[] Start(int n, CancellationToken token) {
        Task[] arr = new Task[n];
        for (int i = 0; i < n; i++) {
            arr[i] = Task.Run((Action)(() => {
                long x = 0;
                while (!token.IsCancellationRequested) {
                    for (int j = 0; j < 5000; j++) { x = ((x * 1103515245 + 12345) & 0x7fffffff); }
                    if (x == 987654321L) { x = 0; }
                }
            }), token);
        }
        return arr;
    }
}
'@ -ErrorAction Stop | Out-Null
} catch {}
function Invoke-Stress([int]$seconds, [int]$samplingMs) {
    $maxCpu = 0.0
    $maxGpu = 0.0
    $maxT = New-Object System.Diagnostics.Stopwatch
    $maxT.Restart()
    $cts = New-Object System.Threading.CancellationTokenSource
    $tasks = @()
    try {
        $tasks = @([ROBurn]::Start($threads, $cts.Token))
    } catch {
    }
    try {
        while ($maxT.Elapsed.TotalSeconds -lt $seconds) {
            Start-Sleep -Milliseconds $samplingMs
            $t = Get-MaxTemps
            if ($t.Cpu -gt $maxCpu) { $maxCpu = $t.Cpu }
            if ($t.Gpu -gt $maxGpu) { $maxGpu = $t.Gpu }
            if ($maxCpu -ge 98) { break }
        }
    } finally {
        $cts.Cancel()
        try { [System.Threading.Tasks.Task]::WaitAll($tasks) } catch {}
        $cts.Dispose()
    }
    [pscustomobject]@{ MaxCpu = [math]::Round($maxCpu, 1); MaxGpu = [math]::Round($maxGpu, 1) }
}

$idleBefore = 0.0; $idleAfter = 0.0
$before = [pscustomobject]@{ MaxCpu = 0.0; MaxGpu = 0.0 }
$after = [pscustomobject]@{ MaxCpu = 0.0; MaxGpu = 0.0 }
$clockBefore = $null; $clockAfter = $null; $clockVerdict = 'not-run'; $clockOk = $false
if (-not $UndervoltOnly -and -not $DryRun) {
    Start-Sleep -Seconds 5
    $idleBefore = Get-IdleTemp 10
    $clockBefore = Measure-RosClock
    $before = Invoke-Stress 45 2500
    # The power plan step measured the clock before anything was tuned. Turbo there but not here = an earlier step lost it.
    $ref = $null
    try {
        $cc = Get-Content -LiteralPath (Join-Path $dir 'clock-check.json') -Raw -ErrorAction Stop | ConvertFrom-Json
        if ($cc.stage -eq 'power-plan' -and $cc.cpu -eq $cpuNow -and ((Get-Date) - [datetime]$cc.at).TotalHours -lt 24) { $ref = $cc.before }
    } catch {}
    if (-not $clockBefore) { $clockVerdict = 'unknown'; Note 'the clock speed could not be measured: no power setting was changed' }
    elseif (-not (Test-RosTurbo $clockBefore)) {
        if (Test-RosTurbo $ref) {
            $clockVerdict = 'lost-turbo'
            Note 'turbo worked before tuning and is gone now: the earlier power plan is being put back'
            $rp = Join-Path $PSScriptRoot 'repair-power-plan.ps1'
            if (Test-Path -LiteralPath $rp) { & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File $rp -Force | ForEach-Object { Note ('repair: ' + $_) } }
        } else {
            $clockVerdict = 'no-turbo-before'
            Note ("no turbo before tuning (one core {0} %, all cores {1} % of the base clock): nothing was changed. This is probably a BIOS setting (Turbo Boost, Core Performance Boost, Speed Shift), a power limit or cooling." -f $clockBefore.single, $clockBefore.all)
            foreach ($cap in @(Get-RosClockCaps)) { Note ('possible reason: ' + $cap) }
        }
    }
    else { $clockOk = $true; Note ("clock before: one core {0} %, all cores {1} % of base, peak {2} MHz" -f $clockBefore.single, $clockBefore.all, $clockBefore.peakMHz) }
}

$thermalClass = [string]$machine.thermal.class
$classSource = 'acpi-idle'
if ($before.MaxCpu -gt 0) {
    $thermalClass = $(if ($before.MaxCpu -ge 90) { 'hot' } elseif ($before.MaxCpu -ge 80) { 'warm' } else { 'cool' })
    $classSource = 'load'
    Note ("thermal class '{0}' from a 45 s all-core load (max {1} C, idle {2} C)" -f $thermalClass, $before.MaxCpu, $idleBefore)
} else {
    if (-not $thermalClass) { $thermalClass = 'unknown' }
    Note ("thermal class '{0}' from the idle ACPI zone (no load sensor)" -f $thermalClass)
}

$eppAc = 0; $eppDc = 40
if ($chassis -eq 'laptop') {
    switch ($thermalClass) {
        'hot'  { $eppAc = 80; $eppDc = 160 }
        'warm' { $eppAc = 48; $eppDc = 128 }
        'cool' { $eppAc = 32; $eppDc = 96 }
        default { $eppAc = 48; $eppDc = 128 }
    }
}
$eppAcPct = [int][Math]::Round($eppAc * 100 / 255); $eppDcPct = [int][Math]::Round($eppDc * 100 / 255)

if ($machine -and -not $DryRun) {
    try {
        if ($machine.thermal) {
            $machine.thermal | Add-Member -NotePropertyName class -NotePropertyValue $thermalClass -Force
            $machine.thermal | Add-Member -NotePropertyName classSource -NotePropertyValue $classSource -Force
            $machine.thermal | Add-Member -NotePropertyName loadMaxC -NotePropertyValue $before.MaxCpu -Force
            $machine.thermal | Add-Member -NotePropertyName idleC -NotePropertyValue $idleBefore -Force
        }
        if ($machine.tuned) {
            $machine.tuned | Add-Member -NotePropertyName eppAc -NotePropertyValue $eppAc -Force
            $machine.tuned | Add-Member -NotePropertyName eppDc -NotePropertyValue $eppDc -Force
        }
        $machine | Add-Member -NotePropertyName profile -NotePropertyValue ("{0}-{1}-{2}" -f $vendor, $chassis, $thermalClass) -Force
        $machine | ConvertTo-Json -Depth 6 | Out-File $mj -Encoding ascii
    } catch {}
}

$plan = New-Object System.Collections.Generic.List[psobject]
function Add-Plan([string]$guid, [string]$name, $ac, $dc, [string]$why) { [void]$plan.Add([pscustomobject]@{ guid = $guid; name = $name; ac = $ac; dc = $dc; why = $why }) }
$G = @{
    MINCORES = '0cc5b647-c1df-4637-891a-dec35c318583'; MAXCORES = 'ea062031-0e34-4ff1-9b6d-eb1059334028'
    MAXSTATE = 'bc5038f7-23e0-4960-96da-33abaf5935ec'; MINSTATE = '893dee8e-2bef-41e0-89c6-b55d0929964c'
    EPP = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; EPP1 = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'
    BOOST = 'be337238-0d82-4146-a960-4f3749d470c7'
}
if (-not $UndervoltOnly -and ($clockOk -or $DryRun)) {
    if ($vendor -eq 'amd') {
        Add-Plan $G.MAXSTATE 'max processor state' 100 $null 'full clocks on AC'
        Add-Plan $G.MAXCORES 'core parking max cores' 100 $null 'every core available'
        if ($chassis -eq 'desktop') {
            if ($x3dDual) { Note 'dual-CCD X3D: core parking left alone (the 3D V-Cache driver parks the non-cache CCD for games)' }
            else { Add-Plan $G.MINCORES 'core parking min cores' 100 $null 'no core wake-up latency (desktop)' }
            Add-Plan $G.MINSTATE 'min processor state' 100 $null 'no clock ramp-up latency (desktop; checked by the idle guard)'
            Add-Plan $G.EPP 'EPP' 0 $null 'maximum performance preference (desktop)'
            Add-Plan $G.BOOST 'boost mode' 2 $null 'aggressive boost (desktop)'
        } else {
            Note 'laptop: min processor state and core parking keep the power plan values (forcing 100 % only adds heat and fan noise)'
            Add-Plan $G.EPP 'EPP' $eppAcPct $eppDcPct ("{0} laptop: performance-leaning EPP" -f $thermalClass)
            $boost = $(if ($thermalClass -eq 'hot') { 1 } else { 2 })
            Add-Plan $G.BOOST 'boost mode' $boost $null $(if ($boost -eq 1) { 'hot laptop: boost Enabled, not Aggressive (less heat soak)' } else { 'aggressive boost on AC' })
        }
    } elseif ($vendor -eq 'intel') {
        Note 'Intel: only the energy preference is tuned. Turbo, Speed Shift, idle states, core parking and P/E-core scheduling stay at the Windows default for this CPU'
        $capNow = Get-PowerIndex $G.MAXSTATE
        if ($capNow -and $capNow.ac -lt 100) { Add-Plan $G.MAXSTATE 'max processor state' 100 $null 'it was below 100 %, which blocks turbo' }
        $boostNow = Get-PowerIndex $G.BOOST
        if ($boostNow -and $boostNow.ac -eq 0) { Add-Plan $G.BOOST 'boost mode' 2 $null 'boost was turned off; 2 is the Windows default' }
        $iac = $(if ($chassis -eq 'desktop') { 0 } else { $eppAcPct }); $idc = $(if ($chassis -eq 'desktop') { $null } else { $eppDcPct })
        Add-Plan $G.EPP 'EPP (first core class)' $iac $idc 'performance-leaning energy preference'
        Add-Plan $G.EPP1 'EPP (second core class)' $iac $idc 'performance-leaning energy preference'
    } else { Note 'unknown processor vendor: power settings left alone' }
}

$bkPath = Join-Path $dir 'autotune-backup.json'
$backup = $null
if (Test-Path -LiteralPath $bkPath) { try { $backup = Get-Content -LiteralPath $bkPath -Raw | ConvertFrom-Json } catch {} }
if (-not $backup -or [string]$backup.scheme -ne $scheme) { $backup = [pscustomobject]@{ scheme = $scheme; createdAt = (Get-Date).ToString('s'); settings = @() } }
$known = @{}; foreach ($s in @($backup.settings)) { if ($s.guid) { $known[[string]$s.guid] = $s } }
$readable = New-Object System.Collections.Generic.List[psobject]
foreach ($p in $plan) {
    $cur = Get-PowerIndex $p.guid
    if (-not $cur) { Note ("{0} cannot be read on this PC: not changed" -f $p.name); continue }
    if (-not $known.ContainsKey($p.guid)) { $e = [pscustomobject]@{ guid = $p.guid; name = $p.name; ac = $cur.ac; dc = $cur.dc }; $backup.settings = @($backup.settings) + $e; $known[$p.guid] = $e }
    [void]$readable.Add($p)
}
$plan = $readable

$applied = New-Object System.Collections.Generic.List[string]
if ($onAc -and -not $DryRun -and $plan.Count -gt 0 -and $scheme) {
    $bkOk = $false
    try { $backup | ConvertTo-Json -Depth 4 | Out-File $bkPath -Encoding ascii -Force -ErrorAction Stop; $bkOk = $true } catch {}
    if (-not $bkOk) { Note 'the backup file could not be written: no power setting was changed'; $plan = New-Object System.Collections.Generic.List[psobject] }
    foreach ($p in $plan) {
        powercfg -setacvalueindex SCHEME_CURRENT $subP $p.guid $p.ac | Out-Null
        if ($null -ne $p.dc) { powercfg -setdcvalueindex SCHEME_CURRENT $subP $p.guid $p.dc | Out-Null }
        [void]$applied.Add(("{0}={1}{2}" -f $p.name, $p.ac, $(if ($null -ne $p.dc) { '/' + $p.dc } else { '' })))
    }
    powercfg -setactive SCHEME_CURRENT | Out-Null
}
foreach ($p in $plan) { Note ("{0} {1} -> {2}{3}: {4}" -f $(if ($DryRun) { 'would set' } else { 'set' }), $p.name, $p.ac, $(if ($null -ne $p.dc) { ' (battery ' + $p.dc + ')' } else { '' }), $p.why) }

function Restore-Setting([string]$guid) {
    $b = $known[$guid]
    if (-not $b) { return }
    powercfg -setacvalueindex SCHEME_CURRENT $subP $guid ([int]$b.ac) | Out-Null
    powercfg -setdcvalueindex SCHEME_CURRENT $subP $guid ([int]$b.dc) | Out-Null
}

$undervoltApplied = $false
$undervoltNote = 'none'
function Get-RyzenAdj {
    $raDir = Join-Path $dir 'ryzenadj'
    New-Item -ItemType Directory -Force -Path $raDir | Out-Null
    & icacls.exe $raDir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' 2>&1 | Out-Null
    $exe = Join-Path $raDir 'ryzenadj.exe'
    if (Test-Path $exe) { return $exe }
    $zip = Join-Path $raDir 'ryzenadj.zip'
    try {
        $assets = Invoke-RestMethod -Uri 'https://api.github.com/repos/FlyGoat/RyzenAdj/releases/latest' -UseBasicParsing -TimeoutSec 60
        $asset = $assets.assets | Where-Object { $_.name -match 'win' } | Select-Object -First 1
        if (-not $asset) { $asset = $assets.assets | Select-Object -First 1 }
        if ($asset) {
            $raOk = $false
            for ($i = 1; $i -le 3 -and -not $raOk; $i++) {
                try {
                    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing -TimeoutSec 120
                    if ((Get-Item $zip -ErrorAction Stop).Length -ge 102400) { $raOk = $true }
                } catch {
                    if ($i -lt 3) { Start-Sleep -Seconds (10 * $i) }
                }
            }
            if (-not $raOk) { Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue }
            if ($raOk) { Expand-Archive -LiteralPath $zip -DestinationPath $raDir -Force }
            $found = Get-ChildItem $raDir -Filter 'ryzenadj.exe' -Recurse | Select-Object -First 1
            if ($found -and $found.FullName -ne $exe) { Copy-Item -LiteralPath $found.FullName -Destination $exe -Force }
        }
    } catch {
    }
    Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
    if (Test-Path $exe) { return $exe }
    return $null
}

if ($DryRun) {
    if ($vendor -eq 'amd' -and $chassis -eq 'laptop') { $undervoltNote = 'would try a Curve Optimizer -' + $(if ($thermalClass -eq 'hot') { [Math]::Min($Curve, 5) } else { $Curve }) + ' with RyzenAdj (mobile Ryzen only), verified by a WHEA check' }
    else { $undervoltNote = 'not automated on this CPU' }
}
elseif ($onAc -and $vendor -eq 'amd') {
    $adj = Get-RyzenAdj
    if ($adj) {
        $effCurve = $Curve
        if ($thermalClass -eq 'hot') { $effCurve = [Math]::Min($Curve, 5) }
        $co = 0x100000 - $effCurve
        $t0 = Get-Date
        $ra = & $adj --set-coall=$co --max-performance 2>&1
        $raExit = $LASTEXITCODE
        $raFailed = ($raExit -ne 0) -or ([string]($ra | Out-String) -match '(?i)unsupported|not supported|err(or)?[: ]|fail')
        if (-not $raFailed) {
            $probe = Invoke-Stress 30 2500
            $saveThreads = $threads; $threads = 1
            $probe1 = Invoke-Stress 30 2500
            $threads = $saveThreads
            Start-Sleep -Seconds 20
        }
        $wheaAfter = 0
        try { $wheaAfter = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; ID = 18, 19, 20, 46, 47 } -MaxEvents 200 -ErrorAction SilentlyContinue | Where-Object { $_.TimeCreated -gt $t0 }).Count } catch {}
        if ($raFailed) {
            $undervoltNote = 'RyzenAdj cannot drive this CPU (desktop Ryzen or unsupported SMU) - undervolt skipped'
        } elseif ($wheaAfter -gt 0) {
            try { & $adj --set-coall=0x100000 --max-performance 2>&1 | Out-Null } catch {}
            $undervoltNote = "Curve Optimizer -$effCurve produced $wheaAfter WHEA error(s) under test - rolled back to 0"
        } else {
            $undervoltApplied = $true
            $undervoltNote = "Curve Optimizer -$effCurve (all-core) passed all-core, single-core and idle checks; re-applied at every logon by a watchdog"
            $setFile = Join-Path $dir 'ryzenadj\ryzen-set.ps1'
            Set-Content -LiteralPath (Join-Path $dir 'ryzenadj\cpu.txt') -Value $cpuNow -Encoding ascii -Force
            $setContent = @'
$ErrorActionPreference = 'SilentlyContinue'
$d = Join-Path $env:ProgramData 'ReimaginedOS\ryzenadj'
$adj = Join-Path $d 'ryzenadj.exe'
$stamp = Join-Path $d 'last-ok.txt'
if (-not (Test-Path -LiteralPath $adj)) { exit 0 }
function Drop([string]$why) {
    & "$env:SystemRoot\System32\schtasks.exe" /delete /tn 'ReimaginedOS\RyzenUndervolt' /f | Out-Null
    Set-Content -LiteralPath (Join-Path $d 'UNDERVOLT-ROLLED-BACK.txt') -Value ('Undervolt removed ' + (Get-Date) + ' after: ' + $why) -Encoding ascii
    exit 0
}
$cpuFile = Join-Path $d 'cpu.txt'
if (Test-Path -LiteralPath $cpuFile) {
    $was = ([string](Get-Content -LiteralPath $cpuFile -Raw)).Trim()
    $now = ([string](Get-CimInstance Win32_Processor | Select-Object -First 1).Name).Trim()
    if ($was -and $now -and $was -ne $now) { Drop ('CPU changed: ' + $was + ' -> ' + $now) }
}
$since = if (Test-Path -LiteralPath $stamp) { (Get-Item -LiteralPath $stamp).LastWriteTime } else { (Get-Date).AddMinutes(-10) }
$bad = @()
$bad += @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $since } -MaxEvents 5)
$bad += @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; Id = 18, 19, 20, 46, 47; StartTime = $since } -MaxEvents 5)
$bad += @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 1001; ProviderName = 'Microsoft-Windows-WER-SystemErrorReporting'; StartTime = $since } -MaxEvents 5)
if ($bad.Count -gt 0) { Drop ((($bad | ForEach-Object { $_.ProviderName + ' ' + $_.Id }) -join ', ')) }
& $adj --set-coall=__CO__ --max-performance | Out-Null
Set-Content -LiteralPath $stamp -Value (Get-Date).ToString('s') -Encoding ascii
'@
            $setContent = $setContent.Replace('__CO__', [string]$co)
            Set-Content -Path $setFile -Value $setContent -Encoding ascii -Force
            Set-Content -Path (Join-Path $dir 'ryzenadj\last-ok.txt') -Value (Get-Date).ToString('s') -Encoding ascii -Force
            Remove-Item -LiteralPath (Join-Path $dir 'ryzenadj\UNDERVOLT-ROLLED-BACK.txt') -Force -ErrorAction SilentlyContinue
            $sch = "$env:SystemRoot\System32\schtasks.exe"
            & $sch /create /tn "ReimaginedOS\RyzenUndervolt" "/tr" "powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$setFile`"" /sc onlogon /ru SYSTEM /rl HIGHEST /f | Out-Null
            Note 'RyzenAdj loads the WinRing0 driver at each logon: kernel anticheats (Vanguard, FACEIT, EA Javelin) may refuse to start - Repair-Tuning removes it'
        }
    } else { $undervoltNote = 'RyzenAdj unavailable (download failed) - undervolt skipped' }
}
elseif ($onAc -and $vendor -eq 'intel') {
    $ts = Join-Path $PSScriptRoot 'throttlestop-apply.ps1'
    if ($IntelUndervolt -and (Test-Path $ts)) {
        $tsOut = powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $ts -InstallThrottleStop | Out-String
        $undervoltNote = ('ThrottleStop (opt-in): ' + $tsOut.Trim())
    } else {
        $undervoltNote = 'Intel undervolt is manual (most 10th-gen+ CPUs lock it; ThrottleStop blocks kernel anticheats) - see PostInstall\Guides\CPU'
    }
}
Note ('undervolt: ' + $undervoltNote)

$rolledBack = ''
if (-not $UndervoltOnly -and -not $DryRun -and $applied.Count -gt 0) {
    Start-Sleep -Seconds 5
    $idleAfter = Get-IdleTemp 10
    $check = Confirm-RosClock $clockBefore
    $clockAfter = $check.After; $clockVerdict = $check.Verdict
    if ($clockVerdict -ne 'ok') {
        foreach ($p in $plan) { Restore-Setting $p.guid }
        powercfg -setactive SCHEME_CURRENT | Out-Null
        $rolledBack = 'clock-' + $clockVerdict
        Note ("clock guard: one core {0} -> {1} %, all cores {2} -> {3} % of base ({4}) - every power change was rolled back" -f $clockBefore.single, $clockAfter.single, $clockBefore.all, $clockAfter.all, $clockVerdict)
    } else { Note ("clock verified: one core {0} -> {1} %, all cores {2} -> {3} % of base" -f $clockBefore.single, $clockAfter.single, $clockBefore.all, $clockAfter.all) }
    if (-not $rolledBack) { $after = Invoke-Stress 45 2500 }
    if (-not $rolledBack -and $comp -and $after.MaxCpu -gt 0) {
        $loadDelta = $after.MaxCpu - $before.MaxCpu
        if ($after.MaxCpu -ge 95 -or ($before.MaxCpu -gt 0 -and $loadDelta -ge 8)) {
            foreach ($p in $plan) { Restore-Setting $p.guid }
            powercfg -setactive SCHEME_CURRENT | Out-Null
            $rolledBack = 'thermal-load'
            Note ("thermal guard: load temperature {0} C (baseline {1} C) - every power change was rolled back" -f $after.MaxCpu, $before.MaxCpu)
        }
        elseif ($chassis -eq 'desktop' -and $idleBefore -gt 0 -and $idleAfter -ge 70 -and ($idleAfter - $idleBefore) -ge 15) {
            Restore-Setting $G.MINSTATE
            powercfg -setactive SCHEME_CURRENT | Out-Null
            $rolledBack = 'idle-min-state'
            Note ("idle guard: idle temperature rose {0} -> {1} C with min state 100 % - min processor state rolled back" -f $idleBefore, $idleAfter)
        }
        else { Note ("verified: load {0} -> {1} C, idle {2} -> {3} C - within limits" -f $before.MaxCpu, $after.MaxCpu, $idleBefore, $idleAfter) }
    }
}
if ($comp) { try { $comp.Close() } catch {} }

$result = [ordered]@{
    version = 3
    ranAt = (Get-Date).ToString('s')
    mode = $(if ($DryRun) { 'dry-run' } elseif ($UndervoltOnly) { 'undervolt-only' } else { 'full' })
    chassis = $chassis
    thermalClass = $thermalClass
    thermalSource = $classSource
    cpu = [ordered]@{
        name = $cpuNow
        vendor = $vendor
        threads = $threads
        idleBeforeC = $idleBefore
        idleAfterC = $idleAfter
        maxBeforeC = $before.MaxCpu
        maxAfterC = $after.MaxCpu
        deltaC = [math]::Round([double]$after.MaxCpu - [double]$before.MaxCpu, 1)
    }
    gpu = [ordered]@{
        maxBeforeC = $before.MaxGpu
        maxAfterC = $after.MaxGpu
    }
    eppAcPercent = $(if ($chassis -eq 'desktop') { 0 } else { $eppAcPct })
    clock = [ordered]@{ verdict = $clockVerdict; before = $clockBefore; after = $clockAfter }
    applied = @($applied)
    rolledBack = $rolledBack
    undervolt = $undervoltApplied
    undervoltNote = $undervoltNote
    curve = ($(if ($vendor -eq 'amd' -and $undervoltApplied) { '-' + $(if ($thermalClass -eq 'hot') { [Math]::Min($Curve, 5) } else { $Curve }) } else { 'n/a' }))
    decisions = @($decisions)
}
if (-not $DryRun) {
    if (-not $UndervoltOnly) { Save-RosClockResult 'auto-tune' $clockBefore $clockAfter $clockVerdict $(if ($rolledBack) { 'rolled-back' } elseif ($applied.Count) { 'kept' } else { 'nothing-changed' }) }
    $tmpHw = Join-Path $dir 'hardware.json.new'
    $result | ConvertTo-Json -Depth 5 | Out-File $tmpHw -Encoding ascii
    Move-Item -LiteralPath $tmpHw -Destination (Join-Path $dir 'hardware.json') -Force
    try {
        $s = 'HKLM:\SOFTWARE\ReimaginedOS\State'
        if (-not (Test-Path -LiteralPath $s)) { New-Item -Path $s -Force | Out-Null }
        Set-ItemProperty -Path $s -Name 'autotune' -Value $result.ranAt -Type String -Force
    } catch {}
}
$report = @(
    'ReimaginedOS hardware auto-tune report'
    ('=' * 40)
    ('run:      ' + $result.ranAt + '  (' + $result.mode + ')')
    ('machine:  ' + $cpuNow + ' / ' + $chassis + ' / thermal ' + $thermalClass + ' (' + $classSource + ')')
    ''
    'decisions:'
) + @($decisions | ForEach-Object { ' - ' + $_ }) + @(
    ''
    'undo: Scripts\restore-tuning.ps1 -AutotuneOnly puts back exactly the values saved in'
    ('      ' + $bkPath)
    '      PostInstall\Repair-Tuning (ToolBox > Tuning & Recovery) undoes all performance tuning to defaults.'
)
$reportFile = Join-Path $dir $(if ($DryRun) { 'autotune-plan.txt' } else { 'autotune-report.txt' })
try { $report | Out-File $reportFile -Encoding ascii -Force } catch {}

$cpuShow = if ($before.MaxCpu -eq 0 -and $after.MaxCpu -eq 0) { 'n/a (sensor unreadable on this CPU)' } else { ('{0}->{1} ({2:+0.0;-0.0}C)' -f $before.MaxCpu, $after.MaxCpu, ([double]$after.MaxCpu - [double]$before.MaxCpu)) }
Write-Output ("AUTOTUNE {0} cpu {1} class={2} applied={3} rolledBack={4} undervolt={5}" -f $result.mode, $cpuShow, $thermalClass, $applied.Count, $(if ($rolledBack) { $rolledBack } else { 'no' }), $undervoltApplied)
if (-not $Silent) { $decisions | ForEach-Object { Write-Output ('  ' + $_) } }
exit 0
