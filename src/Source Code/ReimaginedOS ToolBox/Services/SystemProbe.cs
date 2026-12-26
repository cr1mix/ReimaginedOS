// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class SystemProbe
{
    private const string Script = """
        $ErrorActionPreference = 'SilentlyContinue'; $ProgressPreference = 'SilentlyContinue'
        $r = [ordered]@{}
        $r.admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        $os = Get-CimInstance Win32_OperatingSystem; $cs = Get-CimInstance Win32_ComputerSystem
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $r.os = [string]$os.Caption; $r.displayVersion = [string]$cv.DisplayVersion; $r.build = ([string]$cv.CurrentBuildNumber + '.' + [string]$cv.UBR)
        $r.cpu = [string]((Get-CimInstance Win32_Processor | Select-Object -First 1).Name).Trim()
        $r.ramGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
        $r.gpu = (@(Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }) -join ', ')
        $r.model = ([string]$cs.Manufacturer + ' ' + [string]$cs.Model).Trim()
        $r.uptimeH = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalHours, 1)
        $ro = Get-ItemProperty 'HKLM:\SOFTWARE\ReimaginedOS'; $st = Get-ItemProperty 'HKLM:\SOFTWARE\ReimaginedOS\State'
        $r.roVersion = [string]$ro.Version; $r.roApplied = [string]$ro.AppliedAt; $r.roTier = [string]$st.'svc-tier'
        $opt = Join-Path $env:SystemDrive 'ReimaginedOS-ServiceBackup\options.txt'
        $r.options = @(if (Test-Path -LiteralPath $opt) { Get-Content -LiteralPath $opt | ForEach-Object { $_.Trim() } | Where-Object { $_ } })
        $r.secureBoot = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State').UEFISecureBootEnabled
        $fwt = [string]$env:firmware_type
        if (-not $fwt) { $pe = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control').PEFirmwareType; if ($pe -eq 2) { $fwt = 'UEFI' } elseif ($pe -eq 1) { $fwt = 'Legacy' } }
        $r.firmware = $fwt
        $r.tpmPresent = $null; $r.tpmReady = $null
        if ($r.admin) { try { $t = Get-Tpm -ErrorAction Stop; $r.tpmPresent = [bool]$t.TpmPresent; $r.tpmReady = [bool]$t.TpmReady } catch {} }
        $tw = $null; if ($r.admin) { $tw = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm }
        $r.tpmSpec = [string]$tw.SpecVersion
        $b = @{}; $out = & bcdedit.exe /enum '{current}' 2>$null
        if ($LASTEXITCODE -eq 0) { foreach ($l in $out) { if ($l -match '^(\w+)\s+(.+)$') { $b[$Matches[1].ToLower()] = $Matches[2].Trim() } }; $r.bcd = $b } else { $r.bcd = $null }
        $fw = & bcdedit.exe /enum '{fwbootmgr}' 2>$null
        if ($LASTEXITCODE -eq 0) { $d = $fw | Select-String -Pattern '^displayorder\s+(\S+)' | Select-Object -First 1; if ($d) { $r.fwFirst = $d.Matches[0].Groups[1].Value } }
        $dg = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard
        $r.vbsStatus = $dg.VirtualizationBasedSecurityStatus; $r.vbsRunning = @($dg.SecurityServicesRunning)
        $r.vbsOptOut = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard').HyperVVirtualizationBasedSecurityOptout
        $r.blocklist = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config').VulnerableDriverBlocklistEnable
        $mo = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel').MitigationOptions
        $r.mitAllOff = [bool]($mo -and (@($mo | Where-Object { $_ -ne 0x22 }).Count -eq 0))
        try { $r.cfg = [string](Get-ProcessMitigation -System -ErrorAction Stop).CFG.Enable } catch { $r.cfg = '' }
        $r.rtcUtc = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation').RealTimeIsUniversal
        $r.w32time = [string](Get-Service w32time).Status
        $bad = 'WinRing0|RwDrv|inpoutx64|AsIO|GLCKIO|HwRwDrv|Rtcore|ene\.sys|\bgdrv'
        $r.badDrivers = @(Get-CimInstance Win32_SystemDriver | Where-Object { $_.State -eq 'Running' -and (($_.Name -match $bad) -or ([string]$_.PathName -match $bad)) } | ForEach-Object { $_.Name + ' (' + [string]$_.PathName + ')' })
        $r.eaac = [string](Get-Service 'EAAntiCheatService').Status
        $cv = [string](Get-CimInstance Win32_Processor | Select-Object -First 1).Manufacturer
        $r.cpuVendor = $(if ($cv -match 'Intel') { 'intel' } elseif ($cv -match 'AMD') { 'amd' } else { '' })
        foreach ($s in @(@('bcdBootmgr', '{bootmgr}'), @('bcdGlobal', '{globalsettings}'))) {
            $b = @{}; $out = & bcdedit.exe /enum $s[1] 2>$null
            if ($LASTEXITCODE -eq 0) { foreach ($l in $out) { if ($l -match '^(\w+)\s+(.+)$') { $b[$Matches[1].ToLower()] = $Matches[2].Trim() } }; $r[$s[0]] = $b } else { $r[$s[0]] = $null }
        }
        $tt = @{}; foreach ($l in @(& tpmtool.exe getdeviceinformation 2>$null)) { if ($l -match '^-?\s*(TPM Present|TPM Version|Ready For Attestation|Is Capable For Attestation):\s*(\S+)') { $tt[$Matches[1]] = $Matches[2] } }
        $r.tpmtool = $tt
        $r.dgAvailable = @($dg.AvailableSecurityProperties)
        $r.iommuFlags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers').IOMMUFlags
        $r.hvciReg = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity').Enabled
        $r.wdFile = $null; try { $r.wdFile = [bool](Test-Path -LiteralPath (Join-Path $env:SystemRoot 'System32\drivers\wd\WdBoot.sys') -ErrorAction Stop) } catch {}
        $r.wdStart = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\WdBoot').Start
        $r.mbState = 'unknown'; $r.mbHasElam = $null
        try {
            $md = Join-Path $env:SystemRoot 'Logs\MeasuredBoot'
            $ml = $(if (Test-Path -LiteralPath $md -ErrorAction Stop) { Get-ChildItem -LiteralPath $md -Filter '*.log' -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 1 })
            if (-not $ml) { $r.mbState = 'none' }
            else {
                $r.mbState = $(if ($ml.LastWriteTime -ge $os.LastBootUpTime.AddMinutes(-5)) { 'current' } else { 'old' })
                $mb = [IO.File]::ReadAllBytes($ml.FullName)
                $r.mbHasElam = ([Text.Encoding]::Unicode.GetString($mb).IndexOf('WdBoot', [StringComparison]::OrdinalIgnoreCase) -ge 0) -or ([Text.Encoding]::Unicode.GetString($mb, 1, $mb.Length - 1).IndexOf('WdBoot', [StringComparison]::OrdinalIgnoreCase) -ge 0)
            }
        } catch {}
        $r.eac = 'unknown'
        try { $es = @(Get-CimInstance Win32_Service -Filter "Name LIKE 'EasyAntiCheat%'" -ErrorAction Stop); $r.eac = $(if ($es.Count) { @($es | ForEach-Object { $_.Name + ': ' + $_.State + ', ' + $_.StartMode }) -join '; ' } else { 'none' }) } catch {}
        $r.bitlocker = $null
        if ($r.admin) { try { $r.bitlocker = ((Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -ErrorAction Stop | Where-Object { $_.DriveLetter -eq $env:SystemDrive }).ProtectionStatus -eq 1) } catch {} }
        $r | ConvertTo-Json -Depth 4 -Compress
        """;

    public static JsonElement? Last { get; private set; }

    public static async Task<JsonElement?> RunAsync()
    {
        var r = await ScriptRunner.ReadPowerShellAsync(Script, 120_000);
        var json = r.Output.Split('\n').Select(l => l.Trim()).LastOrDefault(l => l.StartsWith("{"));
        if (json == null) { LogService.Warn("System probe returned no data"); return null; }
        try { Last = JsonDocument.Parse(json).RootElement.Clone(); }
        catch (Exception ex) { LogService.Warn("System probe parse failed: " + ex.Message); return null; }
        return Last;
    }

    public static string Str(this JsonElement e, string name)
    {
        if (!e.TryGetProperty(name, out var v)) return "";
        return v.ValueKind switch { JsonValueKind.String => v.GetString() ?? "", JsonValueKind.Null or JsonValueKind.Undefined => "", _ => v.ToString() };
    }

    public static int? Int(this JsonElement e, string name) =>
        e.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetInt32(out var i) ? i : null;

    public static bool? Bool(this JsonElement e, string name) =>
        e.TryGetProperty(name, out var v) ? v.ValueKind switch { JsonValueKind.True => true, JsonValueKind.False => false, _ => null } : null;

    public static List<string> List(this JsonElement e, string name)
    {
        if (!e.TryGetProperty(name, out var v)) return new();
        if (v.ValueKind == JsonValueKind.Array) return v.EnumerateArray().Select(x => x.ToString()).ToList();
        if (v.ValueKind == JsonValueKind.String) return new() { v.GetString() ?? "" };
        if (v.ValueKind == JsonValueKind.Number) return new() { v.ToString() };
        return new();
    }

    public static string? Bcd(this JsonElement e, string key)
    {
        if (!e.TryGetProperty("bcd", out var b) || b.ValueKind != JsonValueKind.Object) return null;
        return b.TryGetProperty(key, out var v) ? v.GetString() : "";
    }

    public static bool BcdReadable(this JsonElement e) => e.TryGetProperty("bcd", out var b) && b.ValueKind == JsonValueKind.Object;
}
