// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

/// <summary>
/// What Easy Anti-Cheat needs for Fortnite, read-only. Anything that cannot be read is Unknown, never OK.
/// </summary>
public static class EacService
{
    private const string GlobalVariable = "{8be4df61-93ca-11d2-aa0d-00e098032b8c}";

    public sealed record FirmwareMode(bool? SetupMode, bool? AuditMode, bool? DeployedMode, bool? VendorKeys, bool AuditSupported);

    private const string RestartNote = " Restart To UEFI below opens the BIOS.";

    /// <summary>The three messages Epic documents, each judged from the checks that can cause it.</summary>
    public static List<CheckResult> Messages(JsonElement e, List<CheckResult> checks)
    {
        CheckResult C(string name) => checks.First(c => c.Name == name);
        var vendor = e.Str("cpuVendor");

        CheckResult Card(string message, string[] from, string fine, string steps)
        {
            var hit = from.Select(C).Where(c => c.State is CheckState.Fail or CheckState.Warn).ToList();
            var unknown = from.Select(C).Where(c => c.State == CheckState.Unknown).ToList();
            var state = hit.Any(c => c.State == CheckState.Fail) ? CheckState.Fail : hit.Count > 0 ? CheckState.Warn : unknown.Count > 0 ? CheckState.Unknown : CheckState.Pass;
            return new CheckResult
            {
                Name = message,
                State = state,
                Label = state switch { CheckState.Fail => "Cause found", CheckState.Warn => "Possible cause", CheckState.Pass => "No cause found", _ => "Unknown" },
                Detail = hit.Count > 0 ? "Look at: " + string.Join(", ", hit.Select(c => c.Name))
                    : unknown.Count > 0 ? "Could not be read: " + string.Join(", ", unknown.Select(c => c.Name)) : fine,
                Hint = steps,
            };
        }

        return new List<CheckResult>
        {
            Card("TPM Attestation failed: Unable to verify Secure Boot. Event missing from Measured Bootlog",
                new[] { "Secure Boot state", "Secure Boot mode", "TPM attestation", "Measured boot log", "Early-launch driver", "Boot values" },
                "Windows records the boot and nothing here explains the message.",
                "1. Fix what is listed above; Restore boot and kernel protection handles the Windows side. 2. In the BIOS, turn on Secure Boot in Standard mode (not Custom or Audit) and the TPM: "
                + TpmName(vendor) + ". 3. Update the BIOS from the maker of your PC or motherboard. 4. Restart, do not only shut down." + RestartNote),
            Card("Boot validation failed: PCR mismatch",
                new[] { "Secure Boot state", "TPM attestation", "Measured boot log", "Boot values", "Boot loader order" },
                "The measured boot looks complete, so the firmware is the most likely cause.",
                "The TPM and the boot log disagree. Epic's advice is a current BIOS with TPM and Secure Boot on. Restart once more after a BIOS update or a BIOS change. If it stays, only the PC or motherboard maker can fix it with a BIOS update."),
            Card("IOMMU is required to play",
                new[] { "IOMMU / DMA protection", "IOMMU override", "Hypervisor" },
                "Windows reports DMA protection.",
                (vendor switch
                {
                    "intel" => "In the BIOS, turn on VT-d (also called Intel Virtualization Technology for Directed I/O). It is separate from Intel VT-x.",
                    "amd" => "In the BIOS, set IOMMU (AMD-Vi) to Enabled, not Auto. SVM Mode is the separate CPU virtualization setting.",
                    _ => "In the BIOS, turn on VT-d (Intel) or IOMMU / AMD-Vi (AMD).",
                }) + RestartNote),
        };
    }

    private static string TpmName(string vendor) => vendor switch { "intel" => "Intel PTT", "amd" => "AMD fTPM", _ => "Intel PTT or AMD fTPM" };

    public static List<CheckResult> Evaluate(JsonElement e, FirmwareMode? fw)
    {
        var list = new List<CheckResult>();
        const string needAdmin = "Could not be read. Run the ToolBox as administrator.";
        var vendor = e.Str("cpuVendor");
        void Add(string name, CheckState s, string detail, string hint = "") => list.Add(new CheckResult { Name = name, State = s, Detail = detail, Hint = hint });

        var sb = e.Int("secureBoot");
        var legacy = e.Str("firmware").Equals("Legacy", StringComparison.OrdinalIgnoreCase);
        if (sb == 1) Add("Secure Boot state", CheckState.Pass, "On");
        else if (sb == 0) Add("Secure Boot state", CheckState.Fail, "Off in the BIOS", "Turn on Secure Boot in the BIOS (often under Boot or Security)." + RestartNote);
        else if (legacy) Add("Secure Boot state", CheckState.Fail, "Windows started in Legacy (CSM) mode", "Secure Boot needs UEFI mode and a GPT disk. Convert the disk with mbr2gpt first, then turn CSM off.");
        else Add("Secure Boot state", CheckState.Unknown, "Windows does not report it");

        if (fw?.SetupMode == null) Add("Secure Boot mode", CheckState.Unknown, needAdmin);
        else if (fw.AuditMode == true) Add("Secure Boot mode", CheckState.Fail, "Audit Mode", "Audit Mode checks nothing. In the BIOS, load the factory Secure Boot keys and choose Standard." + RestartNote);
        else if (fw.SetupMode == true) Add("Secure Boot mode", CheckState.Fail, "Setup Mode: no keys are installed", "In the BIOS, choose Restore Factory Keys (or Install Default Secure Boot Keys), then turn Secure Boot on." + RestartNote);
        else if (fw.VendorKeys == false) Add("Secure Boot mode", CheckState.Warn, "Custom: the factory keys were changed", "Set Secure Boot Mode to Standard and restore the factory keys in the BIOS, unless you need your own keys (Linux)." + RestartNote);
        else Add("Secure Boot mode", CheckState.Pass, fw.DeployedMode == true ? "Deployed Mode, factory keys" : "User Mode" + (fw.VendorKeys == true ? ", factory keys" : ""));

        var tool = e.TryGetProperty("tpmtool", out var t) && t.ValueKind == JsonValueKind.Object ? t : (JsonElement?)null;
        bool? Tpm(string k) => tool is { } o && o.Str(k) is { Length: > 0 } v ? v.Equals("True", StringComparison.OrdinalIgnoreCase) ? true : v.Equals("False", StringComparison.OrdinalIgnoreCase) ? false : null : null;
        var version = tool?.Str("TPM Version") ?? "";
        var present = Tpm("TPM Present");
        var turnOn = $"Turn on {TpmName(vendor)} in the BIOS." + RestartNote;
        if (present == false) Add("TPM attestation", CheckState.Fail, "No TPM found", turnOn);
        else if (present == null || version.Length == 0) Add("TPM attestation", CheckState.Unknown, "tpmtool gave no readable answer");
        else if (!version.StartsWith("2")) Add("TPM attestation", CheckState.Fail, "TPM " + version + ", 2.0 is needed", turnOn);
        else if (Tpm("Is Capable For Attestation") == false) Add("TPM attestation", CheckState.Fail, "TPM 2.0, but not able to attest", "A BIOS (TPM firmware) update from the PC or motherboard maker is the only fix. Do not clear the TPM while BitLocker or a Windows Hello PIN is in use.");
        else if (Tpm("Ready For Attestation") == false) Add("TPM attestation", CheckState.Warn, "TPM 2.0, not ready for attestation yet", "Connect to the internet and restart: Windows prepares it in the background. If it stays, update the BIOS.");
        else if (Tpm("Ready For Attestation") == true && Tpm("Is Capable For Attestation") == true) Add("TPM attestation", CheckState.Pass, "TPM 2.0, ready for attestation");
        else Add("TPM attestation", CheckState.Unknown, "TPM 2.0, but the attestation state could not be read");

        switch (e.Str("mbState"))
        {
            case "current": Add("Measured boot log", CheckState.Pass, "Written at this start of Windows"); break;
            case "old": Add("Measured boot log", CheckState.Warn, "The newest log is older than this start of Windows", "Windows did not record this boot. Check that the TPM is on, then restart."); break;
            case "none": Add("Measured boot log", CheckState.Fail, "No log in C:\\Windows\\Logs\\MeasuredBoot", "Windows only writes it with a working TPM. " + turnOn); break;
            default: Add("Measured boot log", CheckState.Unknown, needAdmin); break;
        }

        var wd = e.Int("wdStart");
        if (e.Bool("wdFile") == false) Add("Early-launch driver", CheckState.Warn, "WdBoot.sys is missing", "Its entry is then missing from the measured boot log. 'sfc /scannow' (Repair Windows Image in ToolBox Extras) brings the file back.");
        else if (e.Bool("wdFile") == null) Add("Early-launch driver", CheckState.Unknown, needAdmin);
        else if (wd == null || wd == 4) Add("Early-launch driver", CheckState.Warn, "WdBoot is turned off", "Older Delete Defender runs turned it off, which removes its entry from the measured boot log. Restore boot and kernel protection turns it back on. Defender stays off.");
        else if (e.Bool("mbHasElam") == false && e.Str("mbState") == "current") Add("Early-launch driver", CheckState.Info, "On, but not in this start's log yet", "Restart and check again.");
        else Add("Early-launch driver", CheckState.Pass, e.Bool("mbHasElam") == true ? "On, and recorded in the measured boot log" : "On");

        AddBootValues(e, list, "Boot values", needAdmin);

        var first = e.Str("fwFirst");
        if (first.Length == 0) Add("Boot loader order", CheckState.Unknown, needAdmin);
        else if (first.Equals("{bootmgr}", StringComparison.OrdinalIgnoreCase)) Add("Boot loader order", CheckState.Pass, "Windows Boot Manager starts first");
        else Add("Boot loader order", CheckState.Warn, "Another entry starts first: " + first, "Another boot loader (GRUB, rEFInd) is measured into the TPM. Put Windows Boot Manager first in the BIOS boot order.");

        var props = e.List("dgAvailable");
        if (props.Count == 0) Add("IOMMU / DMA protection", CheckState.Unknown, "Windows does not report it");
        else if (props.Contains("3")) Add("IOMMU / DMA protection", CheckState.Pass, "Available");
        else Add("IOMMU / DMA protection", CheckState.Warn, "Not available", "Epic asks for it in tournaments. " + (vendor == "amd" ? "Set IOMMU (AMD-Vi) to Enabled in the BIOS." : vendor == "intel" ? "Turn on VT-d in the BIOS." : "Turn on VT-d (Intel) or IOMMU / AMD-Vi (AMD) in the BIOS.") + RestartNote);

        if (e.Int("iommuFlags") == 0) Add("IOMMU override", CheckState.Warn, "GraphicsDrivers\\IOMMUFlags = 0", "Written by the playbook's 'Remove security mitigations'. Restore boot and kernel protection removes it.");
        else Add("IOMMU override", CheckState.Pass, "None");

        if (!e.BcdReadable()) Add("Hypervisor", CheckState.Unknown, needAdmin);
        else if ((e.Bcd("hypervisorlaunchtype") ?? "").Equals("Off", StringComparison.OrdinalIgnoreCase)) Add("Hypervisor", CheckState.Warn, "Turned off at boot", "Restore boot and kernel protection sets it back to Auto.");
        else Add("Hypervisor", CheckState.Pass, "Windows default");

        var vbs = e.Int("vbsStatus");
        var hvci = e.List("vbsRunning").Contains("2");
        if (vbs == null) Add("VBS and Memory integrity", CheckState.Unknown, "Windows does not report it");
        else Add("VBS and Memory integrity", CheckState.Info, (vbs == 2 ? "VBS running" : vbs == 1 ? "VBS on, but not running" : "VBS off") + (hvci ? ", Memory integrity on" : ", Memory integrity off"),
            e.Int("hvciReg") == 0 ? "A registry override keeps Memory integrity off. Restore boot and kernel protection removes it." : "");

        var eac = e.Str("eac");
        if (eac.Length == 0 || eac == "unknown") Add("Easy Anti-Cheat service", CheckState.Unknown, "Could not be read");
        else if (eac == "none") Add("Easy Anti-Cheat service", CheckState.Info, "Not installed", "Normal without Fortnite. With Fortnite installed: Epic Games Launcher > Library > Fortnite > ... > Manage > Verify.");
        else if (eac.Contains("Disabled", StringComparison.OrdinalIgnoreCase)) Add("Easy Anti-Cheat service", CheckState.Fail, eac, "The service may not start. Verify the game files in the launcher; that installs it again.");
        else Add("Easy Anti-Cheat service", CheckState.Pass, eac, "It starts with the game, so Stopped is normal.");
        return list;
    }

    private static void AddBootValues(JsonElement e, List<CheckResult> list, string name, string needAdmin)
    {
        var bad = new List<string>();
        int stores = 0;
        foreach (var (prop, label) in new[] { ("bcd", "{current}"), ("bcdBootmgr", "{bootmgr}"), ("bcdGlobal", "{globalsettings}") })
        {
            if (!e.TryGetProperty(prop, out var b) || b.ValueKind != JsonValueKind.Object) continue;
            stores++;
            foreach (var k in new[] { "integrityservices", "nointegritychecks", "testsigning", "debug", "bootdebug", "disableelamdrivers" })
            {
                var v = b.Str(k);
                if (v.Length > 0 && !AnticheatService.IsNo(v) && !(k == "integrityservices" && v.Equals("Enable", StringComparison.OrdinalIgnoreCase))) bad.Add($"{label} {k} = {v}");
            }
            if (b.Str("nx").Equals("AlwaysOff", StringComparison.OrdinalIgnoreCase)) bad.Add(label + " nx = AlwaysOff");
        }
        list.Add(bad.Count > 0
            ? new CheckResult { Name = name, State = CheckState.Fail, Detail = string.Join("; ", bad), Hint = "Restore boot and kernel protection puts these back to the Windows default." }
            : stores < 3
                ? new CheckResult { Name = name, State = CheckState.Unknown, Detail = needAdmin }
                : new CheckResult { Name = name, State = CheckState.Pass, Detail = "Windows defaults in all three boot stores" });
    }

    // ---- UEFI variables (read only) ----
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern uint GetFirmwareEnvironmentVariableW(string name, string guid, byte[] buffer, uint size);
    [DllImport("advapi32.dll", SetLastError = true)] private static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)] private static extern bool LookupPrivilegeValueW(string? system, string name, out long luid);
    [DllImport("advapi32.dll", SetLastError = true)] private static extern bool AdjustTokenPrivileges(IntPtr token, bool disableAll, ref TokenPrivileges state, uint length, IntPtr previous, IntPtr needed);
    [DllImport("kernel32.dll")] private static extern IntPtr GetCurrentProcess();
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr handle);

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    private struct TokenPrivileges { public uint Count; public long Luid; public uint Attributes; }

    public static FirmwareMode? ReadFirmwareMode()
    {
        if (!Elevation.IsAdmin) return null;
        try
        {
            if (!OpenProcessToken(GetCurrentProcess(), 0x28, out var token)) return null;
            try
            {
                if (!LookupPrivilegeValueW(null, "SeSystemEnvironmentPrivilege", out var luid)) return null;
                var tp = new TokenPrivileges { Count = 1, Luid = luid, Attributes = 2 };
                if (!AdjustTokenPrivileges(token, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero) || Marshal.GetLastWin32Error() != 0) return null;
            }
            finally { CloseHandle(token); }

            // 203 = the firmware has no such variable (Audit and Deployed Mode need UEFI 2.5)
            bool? Read(string name, out bool supported)
            {
                var b = new byte[8];
                var n = GetFirmwareEnvironmentVariableW(name, GlobalVariable, b, 8);
                supported = n > 0 || Marshal.GetLastWin32Error() != 203;
                return n > 0 ? b[0] != 0 : null;
            }
            var setup = Read("SetupMode", out _);
            var audit = Read("AuditMode", out var auditSupported);
            return new FirmwareMode(setup, audit, Read("DeployedMode", out _), Read("VendorKeys", out _), auditSupported);
        }
        catch (Exception ex) { LogService.Warn("Secure Boot mode could not be read: " + ex.Message); return null; }
    }
}
