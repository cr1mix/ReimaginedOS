# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
# ReimaginedOS 0.3 diagnostics. READ-ONLY: it changes no setting. It writes one text file and shows you where it is.
# It loads the processor for about 20 seconds to measure the real clock. Close games first.
#   Right-click Start > Terminal (Admin), then:
#   powershell -ExecutionPolicy Bypass -File .\Collect-0.3-Diagnostics.ps1
# Left out on purpose: serial numbers, PC name, user name, network addresses, TPM keys, BitLocker keys, instance ids.
param([string]$OutFile, [string]$ErrorText, [switch]$NoLoad, [switch]$Quiet)
$ErrorActionPreference = 'SilentlyContinue'; $ProgressPreference = 'SilentlyContinue'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $Quiet) {
    if (-not $admin) { Write-Host 'Not running as administrator: boot values and the Secure Boot mode will show as unknown.' -ForegroundColor Yellow }
    if (-not $ErrorText) { $ErrorText = Read-Host 'Exact Fortnite error text (press Enter if there is none)' }
}
# --- copied from Executables\Scripts\ros-cpu.ps1 so this file works on its own ---
$RosProc = '54533251-82be-4824-96c1-47b60b740d00'
$RosBalanced = '381b4222-f694-41f0-9685-ff5bb260df2e'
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
function Get-RosMedian([double[]]$v) {
    if (-not $v -or $v.Count -eq 0) { return 0.0 }
    $s = @($v | Sort-Object); $n = $s.Count
    if ($n % 2) { return [double]$s[($n - 1) / 2] }
    return ([double]$s[$n / 2 - 1] + [double]$s[$n / 2]) / 2
}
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
function Get-RosActiveScheme { return ([regex]::Match((& powercfg.exe /getactivescheme 2>$null | Out-String), $RosGuidRx)).Value.ToLower() }
function Get-RosPower([string]$Scheme, [string]$Guid, [string]$Sub = $RosProc) {
    $q = & powercfg.exe /qh $Scheme $Sub $Guid 2>$null | Out-String
    if ($LASTEXITCODE -ne 0 -or $q -notmatch [regex]::Escape($Guid)) { return $null }
    $h = [regex]::Matches($q.Substring($q.ToLower().LastIndexOf($Guid.ToLower())), '0x([0-9a-fA-F]{8})')
    if ($h.Count -lt 2) { return $null }
    [pscustomobject]@{ ac = [Convert]::ToUInt32($h[$h.Count - 2].Groups[1].Value, 16); dc = [Convert]::ToUInt32($h[$h.Count - 1].Groups[1].Value, 16) }
}
function Get-RosPowerDefault([string]$Guid, [string]$Sub = $RosProc) {
    $k = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$Sub\$Guid\DefaultPowerSchemeValues\$RosBalanced"
    $d = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
    if (-not $d) { return $null }
    $ac = if ($null -ne $d.ProvAcSettingIndex) { $d.ProvAcSettingIndex } else { $d.ACSettingIndex }
    $dc = if ($null -ne $d.ProvDcSettingIndex) { $d.ProvDcSettingIndex } else { $d.DCSettingIndex }
    if ($null -eq $ac -or $null -eq $dc) { return $null }
    [pscustomobject]@{ ac = [uint32]$ac; dc = [uint32]$dc }
}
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
# --- end of copy ---
$out = New-Object Collections.Generic.List[string]
function Head([string]$t) { $out.Add(''); $out.Add("== $t ==") }
function Row([string]$k, $v) { if ($null -eq $v -or ($v -is [string] -and $v -eq '')) { $v = 'unknown' }; $out.Add(('{0,-34} {1}' -f $k, ((@($v) | ForEach-Object { [string]$_ }) -join ', '))) }
function Say([string]$t) { if (-not $Quiet) { Write-Host $t } }
function RegV([string]$p, [string]$n) { $k = Get-Item -LiteralPath $p; if (-not $k) { return 'key not present' }; if ($k.GetValueNames() -notcontains $n) { return 'not set' }; return $k.GetValue($n) }

$cpu = Get-RosCpu; $os = Get-CimInstance Win32_OperatingSystem; $cs = Get-CimInstance Win32_ComputerSystem; $bios = Get-CimInstance Win32_BIOS; $bb = Get-CimInstance Win32_BaseBoard
$cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$out.Add('ReimaginedOS diagnostics 0.3'); $out.Add('Created ' + (Get-Date -Format 'yyyy-MM-dd HH:mm'))
if ($ErrorText) { Row 'Fortnite error text' $ErrorText }
Head 'System'
Row 'Processor' $cpu.Name
Row 'Vendor / base clock / threads' "$($cpu.Vendor) / $($cpu.BaseMHz) MHz / $($cpu.Threads)"
Row 'PC' "$($cs.Manufacturer) $($cs.Model)"; Row 'Mainboard' "$($bb.Manufacturer) $($bb.Product)"
Row 'BIOS version and date' "$($bios.SMBIOSBIOSVersion), $(if ($bios.ReleaseDate) { $bios.ReleaseDate.ToString('yyyy-MM-dd') })"
Row 'Windows' "$($os.Caption) $($cv.DisplayVersion) build $($cv.CurrentBuildNumber).$($cv.UBR)"
Row 'Memory' "$([math]::Round($cs.TotalPhysicalMemory / 1GB, 1)) GB"; Row 'Graphics' @(Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name })
Row 'Virtual machine' ([bool](Test-RosVm)); Row 'On battery' ([bool](Test-RosOnBattery)); Row 'Chassis' $cpu.Chassis; Row 'Run as administrator' $admin

Head 'ReimaginedOS'
$ro = Get-ItemProperty 'HKLM:\SOFTWARE\ReimaginedOS'
Row 'Version / applied' "$(if ($ro.Version) { $ro.Version } else { 'not found' }) / $(if ($ro.AppliedAt) { $ro.AppliedAt } else { '-' })"
$st = Get-Item 'HKLM:\SOFTWARE\ReimaginedOS\State'; if ($st) { foreach ($n in $st.GetValueNames()) { Row "State: $n" $st.GetValue($n) } }
$opt = 'C:\ReimaginedOS-ServiceBackup\options.txt'; Row 'Wizard choices' $(if (Test-Path -LiteralPath $opt) { @(Get-Content -LiteralPath $opt | ForEach-Object { $_.Trim() } | Where-Object { $_ }) } else { 'no file' })
foreach ($f in 'clock-check.json', 'hardware.json') { $p = Join-Path $RosData $f; if (Test-Path -LiteralPath $p) { $out.Add("--- $f"); $out.Add((Get-Content -LiteralPath $p -Raw).Trim()) } else { Row $f 'no file' } }

Head 'Clock under load'
if ($NoLoad) { Row 'Measurement' 'skipped (-NoLoad)' } else {
    Say 'Measuring the clock (about 20 seconds)...'
    $m = Measure-RosClock
    if ($m) {
        Row 'One core' "$($m.single) % of base"; Row 'All cores' "$($m.all) % of base"; Row 'Highest clock seen' "$($m.peakMHz) MHz"
        Row 'Turbo' $(if ($m.single -ge 105 -or $m.all -ge 105) { 'works' } else { 'NO TURBO' }); Row 'Performance limit / flags' "$($m.limit) % / $($m.limitFlags)"
    } else { Row 'Measurement' 'could not be measured' }
}
$caps = @(Get-RosClockCaps); Row 'Limits set in Windows' $(if ($caps.Count) { $caps } else { 'none found' })
$ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Processor-Power'; Id = 37; StartTime = (Get-Date).AddDays(-14) } -MaxEvents 200)
Row 'Firmware limited the CPU (id 37)' "$($ev.Count) event(s) in 14 days"

Head 'Active power plan'
$sch = Get-RosActiveScheme; Row 'Plan' (([regex]::Match((& powercfg.exe /getactivescheme | Out-String), "($RosGuidRx)\s+\((.+)\)")).Value)
Row 'All plans' @(& powercfg.exe /list | ForEach-Object { $x = [regex]::Match($_, "$RosGuidRx\s+\((.+)\)\s*(\*?)"); if ($x.Success) { $x.Groups[1].Value + $x.Groups[2].Value } })
$out.Add('Processor settings that differ from the Windows default for this CPU (setting: AC/DC now, AC/DC default)')
$cur = $null; $name = ''; $hex = @(); $n = 0; $same = 0
foreach ($l in (@(& powercfg.exe /qh $sch $RosProc) + '    end')) {
    if ($l -match '^    \S.*' -and $l -notmatch '0x[0-9a-fA-F]{8}\s*$') {
        if ($cur -and $hex.Count -ge 2) {
            $ac = $hex[-2]; $dc = $hex[-1]; $n++; $d = Get-RosPowerDefault $cur
            if ($d -and $d.ac -eq $ac -and $d.dc -eq $dc) { $same++ } else { $out.Add("  $cur $name $ac/$dc, default $(if ($d) { "$($d.ac)/$($d.dc)" } else { 'unknown' })") }
        }
        $g = [regex]::Match($l, "($RosGuidRx)(.*)$"); $cur = $g.Groups[1].Value; $name = $g.Groups[2].Value.Trim(); $hex = @()
    } elseif ($l -match '0x([0-9a-fA-F]{8})\s*$') { $hex += [Convert]::ToInt64($Matches[1], 16) }
}
Row 'Settings read / at default' "$n / $same"

Head 'Devices and services that control the clock'
$dev = @(Get-PnpDevice -PresentOnly | Where-Object { $_.FriendlyName -match 'Dynamic Tuning|Dynamic Platform|Innovation Platform|Platform Monitoring|Signal Processing Controller|RAM Controller|Power Engine|AMD PPM|PMF' })
if ($dev) { foreach ($d in $dev) { Row $d.FriendlyName "$($d.Status) $($d.Problem) [$([regex]::Match([string]$d.InstanceId, 'VEN_\w{4}&DEV_\w{4}').Value)]" } } else { Row 'Devices' 'none found' }
Row 'Disabled devices' $(($x = @(Get-PnpDevice -PresentOnly | Where-Object { [string]$_.Problem -match 'DISABLED$' } | ForEach-Object { $_.FriendlyName })); if ($x.Count) { $x } else { 'none' })
foreach ($s in 'intelppm', 'AmdPPM', 'Processor', 'ipfsvc', 'esifsvc', 'dptftcs', 'Power') { $q = Get-CimInstance Win32_BaseService -Filter "Name='$s'"; Row "Service $s" $(if ($q) { "$($q.State), $($q.StartMode)" } else { 'not present' }) }
$k = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Kernel'
foreach ($v in 'DynamicHeteroCpuPolicyMask', 'DefaultDynamicHeteroCpuPolicy', 'DynamicHeteroCpuPolicyImportant', 'DynamicHeteroCpuPolicyImportantShort', 'DynamicHeteroCpuPolicyImportantPriority') { Row $v (RegV $k $v) }

Head 'Tuning tools and blocked drivers'
foreach ($p in "$env:ProgramFiles\ReimaginedOS\ThrottleStop", "$RosData\ryzenadj", "$RosData\lhm") { Row (Split-Path $p -Leaf) $(if (Test-Path -LiteralPath $p) { 'folder present' } else { 'not present' }) }
Row 'Scheduled tasks' $(($x = @(Get-ScheduledTask | Where-Object { $_.TaskName -match 'ThrottleStop|RyzenUndervolt|ReimaginedOS' } | ForEach-Object { "$($_.TaskName) ($($_.State))" })); if ($x.Count) { $x } else { 'none' })
$bad = 'WinRing0|RwDrv|inpoutx64|AsIO|GLCKIO|HwRwDrv|Rtcore|ene\.sys|\bgdrv|LibreHardware|ThrottleStop'
Row 'Known vulnerable drivers' $(($x = @(Get-CimInstance Win32_SystemDriver | Where-Object { $_.Name -match $bad -or [string]$_.PathName -match $bad } | ForEach-Object { "$($_.Name) ($($_.State))" })); if ($x.Count) { $x } else { 'none' })

Head 'Secure Boot'
Row 'UEFISecureBootEnabled' (RegV 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' 'UEFISecureBootEnabled')
Row 'Firmware type' $(if ($env:firmware_type) { $env:firmware_type } else { switch ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control').PEFirmwareType) { 1 { 'Legacy' } 2 { 'UEFI' } default { 'unknown' } } })
if ($admin) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public static class RosFw {
  [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern uint GetFirmwareEnvironmentVariableW(string n, string g, byte[] b, uint s);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool OpenProcessToken(IntPtr p, uint a, out IntPtr t);
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)] static extern bool LookupPrivilegeValueW(string s, string n, out long l);
  [DllImport("advapi32.dll", SetLastError=true)] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref TP s, uint l, IntPtr p, IntPtr r);
  [DllImport("kernel32.dll")] static extern IntPtr GetCurrentProcess();
  [StructLayout(LayoutKind.Sequential, Pack=4)] struct TP { public uint C; public long L; public uint A; }
  public static string Read(string name) {
    IntPtr t; long l; if (!OpenProcessToken(GetCurrentProcess(), 0x28, out t) || !LookupPrivilegeValueW(null, "SeSystemEnvironmentPrivilege", out l)) return "unknown";
    var tp = new TP { C = 1, L = l, A = 2 }; AdjustTokenPrivileges(t, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
    var b = new byte[8]; uint n = GetFirmwareEnvironmentVariableW(name, "{8be4df61-93ca-11d2-aa0d-00e098032b8c}", b, 8);
    return n > 0 ? b[0].ToString() : (Marshal.GetLastWin32Error() == 203 ? "not supported by this firmware" : "unknown");
  } }
'@
    foreach ($v in 'SecureBoot', 'SetupMode', 'AuditMode', 'DeployedMode', 'VendorKeys') { Row "UEFI $v" ([RosFw]::Read($v)) }
} else { Row 'Secure Boot mode' 'unknown (needs administrator)' }

Head 'TPM'
foreach ($l in @(& tpmtool.exe getdeviceinformation)) { if ($l -match '^-?\s*(TPM Present|TPM Version|Is Initialized|Ready For Attestation|Is Capable For Attestation|Clear Needed To Recover|TPM Has Vulnerable Firmware|Bitlocker PCR7 Binding State):\s*(.+)$') { Row $Matches[1] $Matches[2].Trim() } }

Head 'Measured boot and early-launch driver'
$ml = @(Get-ChildItem -LiteralPath "$env:SystemRoot\Logs\MeasuredBoot" -Filter '*.log' | Sort-Object LastWriteTime -Descending)
Row 'Logs' $ml.Count
if ($ml.Count) {
    Row 'Newest belongs to this start' ($ml[0].LastWriteTime -ge $os.LastBootUpTime.AddMinutes(-5))
    $b = [IO.File]::ReadAllBytes($ml[0].FullName); if ($b) { Row 'Newest log mentions WdBoot' (([Text.Encoding]::Unicode.GetString($b) + [Text.Encoding]::Unicode.GetString($b, 1, $b.Length - 1)) -match 'WdBoot') }
}
Row 'WdBoot.sys file' $(if (Test-Path "$env:SystemRoot\System32\drivers\wd\WdBoot.sys") { [string](Get-AuthenticodeSignature "$env:SystemRoot\System32\drivers\wd\WdBoot.sys").Status + ' signature' } else { 'missing' })
foreach ($s in 'WdBoot', 'WdFilter', 'WinDefend') { Row "$s Start" (RegV "HKLM:\SYSTEM\CurrentControlSet\Services\$s" 'Start') }

Head 'Boot values (only the ones that matter)'
foreach ($store in '{bootmgr}', '{globalsettings}', '{current}') {
    $e = & bcdedit.exe /enum $store 2>$null
    if ($LASTEXITCODE -ne 0) { Row $store 'unknown (needs administrator)'; continue }
    $hits = @($e | Where-Object { $_ -match '^(integrityservices|nointegritychecks|testsigning|debug|bootdebug|disableelamdrivers|nx|hypervisorlaunchtype|vsmlaunchtype|isolatedcontext|flightsigning|safeboot|loadoptions|disabledynamictick|useplatformtick|useplatformclock|x2apicpolicy)\s' } | ForEach-Object { $_ -replace '\s+', ' = ' })
    Row $store $(if ($hits.Count) { $hits } else { 'no overrides' })
}
$fw = & bcdedit.exe /enum '{fwbootmgr}' 2>$null; if ($LASTEXITCODE -eq 0) { Row 'Windows starts first' ([bool]($fw -match '^displayorder\s+\{bootmgr\}')) } else { Row 'Windows starts first' 'unknown (needs administrator)' }

Head 'VBS, Memory integrity, IOMMU'
$dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard
if ($dg) {
    Row 'VBS status' $(switch ($dg.VirtualizationBasedSecurityStatus) { 0 { 'off' } 1 { 'on, not running' } 2 { 'running' } })
    Row 'Services running' $dg.SecurityServicesRunning; Row 'AvailableSecurityProperties' $dg.AvailableSecurityProperties
    Row 'IOMMU / DMA protection' $(if (@($dg.AvailableSecurityProperties).Count -eq 0) { 'unknown' } elseif ($dg.AvailableSecurityProperties -contains 3) { 'available' } else { 'NOT available' })
} else { Row 'Device Guard' 'unknown' }
$d = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
foreach ($v in 'EnableVirtualizationBasedSecurity', 'RequirePlatformSecurityFeatures', 'HyperVVirtualizationBasedSecurityOptout', 'LsaCfgFlags') { Row $v (RegV $d $v) }
Row 'HVCI Enabled' (RegV "$d\Scenarios\HypervisorEnforcedCodeIntegrity" 'Enabled'); Row 'IOMMUFlags' (RegV 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'IOMMUFlags')
Row 'VulnerableDriverBlocklistEnable' (RegV 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config' 'VulnerableDriverBlocklistEnable')
Row 'MitigationOptions' (@(RegV 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel' 'MitigationOptions') -join ' ')

Head 'Anticheat services'
$es = @(Get-CimInstance Win32_Service | Where-Object { $_.Name -match '^(EasyAntiCheat|EAAntiCheat|vgc|FACEIT|BEService)' })
if ($es.Count) { foreach ($s in $es) { Row $s.Name "$($s.State), $($s.StartMode)" } } else { Row 'Services' 'none installed' }

# --- remove personal data ------------------------------------------------------
$text = $out -join "`r`n"
foreach ($s in @($env:COMPUTERNAME, $env:USERNAME, (Split-Path $env:USERPROFILE -Leaf), $bios.SerialNumber, $bb.SerialNumber, (Get-CimInstance Win32_ComputerSystemProduct).UUID, $cs.UserName, $os.RegisteredUser, $os.SerialNumber)) {
    if ($s -and ([string]$s).Trim().Length -ge 3 -and [string]$s -notmatch '^(Default string|To be filled|None|System Serial|User|Admin|Administrator|SYSTEM|Windows User)') { $text = [regex]::Replace($text, '(?i)(?<![\w])' + [regex]::Escape(([string]$s).Trim()) + '(?![\w])', '[removed]') }
}
$text = $text -replace '(?i)([a-z]:\\users\\)[^\\\s"]+', '$1[removed]' -replace 'S-1-5-21-[\d-]+', '[sid]' -replace '(?i)\b[0-9a-f]{2}([:-])(?:[0-9a-f]{2}\1){4}[0-9a-f]{2}\b', '[mac]' -replace '\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b(?!\.\d)', '[ip]' -replace '[\w.+-]+@[\w-]+\.[\w.-]+', '[mail]'
if (-not $OutFile) { $OutFile = Join-Path ([Environment]::GetFolderPath('Desktop')) ('ReimaginedOS-Diagnostics-' + (Get-Date -Format 'yyyyMMdd-HHmm') + '.txt') }
[IO.File]::WriteAllText($OutFile, $text, (New-Object Text.UTF8Encoding $true))
Say ''; Say "Saved: $OutFile"; Say 'Open it and read it before you send it. Nothing was uploaded and no setting was changed.'
