// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class AnticheatService
{
    private static readonly HashSet<string> NoWords = new(StringComparer.OrdinalIgnoreCase)
    {
        "No", "Off", "Disabled", "Nein", "Non", "Nee", "Nej", "Ei", "Nie", "Não", "Nao", "Нет", "Ні", "Не", "否", "いいえ",
        "아니요", "Hayır", "Ne", "Όχι", "לא", "لا", "Tidak", "Không", "Nu", "Nem", "ไม่",
    };

    public static bool IsNo(string v) => NoWords.Contains(v.Trim());

    public static List<CheckResult> Evaluate(JsonElement e)
    {
        var list = new List<CheckResult>();
        bool admin = e.Bool("admin") == true;
        bool bcdOk = e.BcdReadable();
        const string needAdmin = "Needs the ToolBox running as administrator to read.";

        var sb = e.Int("secureBoot");
        list.Add(sb == 1
            ? new CheckResult { Name = "Secure Boot", State = CheckState.Pass, Detail = "Enabled" }
            : sb == null && !e.Str("firmware").Equals("Legacy", StringComparison.OrdinalIgnoreCase)
            ? new CheckResult { Name = "Secure Boot", State = CheckState.Unknown, Detail = "Windows does not report it" }
            : new CheckResult { Name = "Secure Boot", State = CheckState.Fail, Detail = sb == 0 ? "Disabled in firmware" : "Not available (legacy BIOS / CSM boot)",
                Hint = "Required by Battlefield 6 (EA Javelin) and Valorant on Windows 11. Turn it on in UEFI setup (ToolBox Extras > Restart To UEFI). Needs a GPT disk and CSM off." });
        var fwt = e.Str("firmware");
        list.Add(fwt.Equals("UEFI", StringComparison.OrdinalIgnoreCase)
            ? new CheckResult { Name = "UEFI boot", State = CheckState.Pass, Detail = "Booted in UEFI mode" }
            : fwt.Length == 0
                ? new CheckResult { Name = "UEFI boot", State = CheckState.Unknown, Detail = "Could not read the firmware type" }
                : new CheckResult { Name = "UEFI boot", State = CheckState.Fail, Detail = "Booted in " + fwt + " BIOS mode",
                    Hint = "Secure Boot only works in UEFI mode. Convert the disk with 'mbr2gpt /convert /allowFullOS' first, then switch the firmware to UEFI." });

        var tpmPresent = e.Bool("tpmPresent");
        var spec = e.Str("tpmSpec");
        if (!admin) list.Add(new CheckResult { Name = "TPM 2.0", State = CheckState.Unknown, Detail = needAdmin });
        else if (tpmPresent == null) list.Add(new CheckResult { Name = "TPM 2.0", State = CheckState.Unknown, Detail = "Windows does not report it" });
        else if (tpmPresent != true) list.Add(new CheckResult { Name = "TPM 2.0", State = CheckState.Fail, Detail = "No TPM found", Hint = "Battlefield 6 needs TPM 2.0: enable fTPM (AMD) or PTT (Intel) in UEFI setup." });
        else if (!spec.StartsWith("2.")) list.Add(new CheckResult { Name = "TPM 2.0", State = CheckState.Warn, Detail = "TPM spec " + spec, Hint = "TPM 1.2 is not accepted by Battlefield 6." });
        else list.Add(new CheckResult { Name = "TPM 2.0", State = e.Bool("tpmReady") == true ? CheckState.Pass : CheckState.Warn, Detail = e.Bool("tpmReady") == true ? "Present and ready" : "Present but not ready", Hint = e.Bool("tpmReady") == true ? "" : "Open tpm.msc and prepare the TPM." });

        if (!bcdOk)
        {
            list.Add(new CheckResult { Name = "Boot configuration", State = CheckState.Unknown, Detail = needAdmin });
        }
        else
        {
            string B(string k) => e.Bcd(k) ?? "";
            bool yes(string k) { var v = B(k).Trim(); return v.Length > 0 && !NoWords.Contains(v); }

            list.Add(yes("testsigning")
                ? new CheckResult { Name = "Test signing", State = CheckState.Fail, Detail = "testsigning = Yes", Hint = "Unsigned kernel drivers are allowed, so every kernel anticheat refuses to start. Restore boot and kernel protection below fixes it, or run: bcdedit /deletevalue testsigning" }
                : new CheckResult { Name = "Test signing", State = CheckState.Pass, Detail = "Off" });
            list.Add(yes("nointegritychecks")
                ? new CheckResult { Name = "Driver signature enforcement", State = CheckState.Fail, Detail = "nointegritychecks = Yes", Hint = "Driver signature enforcement is off. Restore boot and kernel protection below fixes it." }
                : new CheckResult { Name = "Driver signature enforcement", State = CheckState.Pass, Detail = "Enforced" });
            list.Add(yes("debug") || yes("bootdebug")
                ? new CheckResult { Name = "Kernel debugging", State = CheckState.Fail, Detail = "debug/bootdebug = Yes", Hint = "The kernel debugger is on, so anticheats refuse to start. Restore boot and kernel protection below fixes it." }
                : new CheckResult { Name = "Kernel debugging", State = CheckState.Pass, Detail = "Off" });
            var integ = B("integrityservices");
            list.Add(!string.IsNullOrEmpty(integ) && !integ.Equals("Enable", StringComparison.OrdinalIgnoreCase)
                ? new CheckResult { Name = "Boot integrity services", State = CheckState.Fail, Detail = "integrityservices = " + integ,
                    Hint = "Set by older ReimaginedOS 'Delete Defender' runs. The TPM boot log then shows a patched boot chain: EA Javelin 'Patched Windows boot loader detected' (0xC0010002). Restore boot and kernel protection below fixes it." }
                : new CheckResult { Name = "Boot integrity services", State = CheckState.Pass, Detail = "Windows default" });
            var nx = B("nx");
            list.Add(nx.Equals("AlwaysOff", StringComparison.OrdinalIgnoreCase)
                ? new CheckResult { Name = "DEP (NX)", State = CheckState.Fail, Detail = "AlwaysOff", Hint = "DEP off blocks Vanguard, FACEIT and EA AntiCheat. Restore boot and kernel protection below sets it back to OptIn." }
                : new CheckResult { Name = "DEP (NX)", State = CheckState.Pass, Detail = string.IsNullOrEmpty(nx) ? "OptIn (default)" : nx });
            if (yes("disableelamdrivers"))
                list.Add(new CheckResult { Name = "Early-launch anti-malware", State = CheckState.Warn, Detail = "disableelamdrivers = Yes", Hint = "Early-launch anti-malware is off, which shows in the measured boot log. Restore boot and kernel protection below fixes it." });
            var hv = B("hypervisorlaunchtype");
            list.Add(hv.Equals("Off", StringComparison.OrdinalIgnoreCase)
                ? new CheckResult { Name = "Hypervisor at boot", State = CheckState.Info, Detail = "Off", Hint = "Fine for EA games and Valorant. Memory integrity, WSL 2 and Windows Sandbox can't run until it is back on; Restore boot and kernel protection below sets it back to Auto." }
                : new CheckResult { Name = "Hypervisor at boot", State = CheckState.Pass, Detail = string.IsNullOrEmpty(hv) ? "Auto (default)" : hv });
        }

        var fwFirst = e.Str("fwFirst");
        if (!string.IsNullOrEmpty(fwFirst) && !fwFirst.Equals("{bootmgr}", StringComparison.OrdinalIgnoreCase))
            list.Add(new CheckResult { Name = "Firmware boot order", State = CheckState.Warn, Detail = "First entry: " + fwFirst,
                Hint = "Another boot loader (such as GRUB or rEFInd) starts first and is measured into the TPM log, so EA Javelin closes itself (0xFFFF006F). Run: bcdedit /set {fwbootmgr} displayorder {bootmgr} /addfirst" });

        if (e.Bool("mitAllOff") == true)
            list.Add(new CheckResult { Name = "Exploit protection (system)", State = CheckState.Fail, Detail = "Every system mitigation forced off (MitigationOptions = 22 22 …)",
                Hint = "Left by the old ReimaginedOS mitigations-off script. It forces CFG and CET shadow stacks off for every process, so EA AntiCheat and Vanguard crash or refuse to start. Restore boot and kernel protection below fixes it." });
        else
        {
            var cfg = e.Str("cfg");
            list.Add(cfg.Equals("OFF", StringComparison.OrdinalIgnoreCase)
                ? new CheckResult { Name = "Control Flow Guard", State = CheckState.Warn, Detail = "System CFG off", Hint = "Some anticheats need CFG for their own process. Restore boot and kernel protection below resets Exploit protection to defaults." }
                : new CheckResult { Name = "Exploit protection (system)", State = CheckState.Pass, Detail = string.IsNullOrEmpty(cfg) || cfg.Equals("NOTSET", StringComparison.OrdinalIgnoreCase) ? "Windows defaults (CFG on)" : "CFG " + cfg });
        }

        var vbs = e.Int("vbsStatus");
        var running = e.List("vbsRunning");
        bool hvci = running.Contains("2");
        list.Add(new CheckResult { Name = "Memory integrity (HVCI)", State = CheckState.Info, Detail = hvci ? "Running" : vbs == 2 ? "VBS running, HVCI off" : vbs == 1 ? "VBS configured, not running" : "Off",
            Hint = hvci ? "" : "Optional for EA games and Valorant. Turn it on in Core isolation below if a game asks for it." });
        if (e.Int("vbsOptOut") == 1)
            list.Add(new CheckResult { Name = "VBS opt-out flag", State = CheckState.Warn, Detail = "HyperVVirtualizationBasedSecurityOptout = 1",
                Hint = "Left by old mitigations-off runs. Windows Security can't turn Memory integrity back on while it is set. Restore boot and kernel protection below fixes it." });
        var bl = e.Int("blocklist");
        list.Add(bl == 0
            ? new CheckResult { Name = "Vulnerable driver blocklist", State = CheckState.Warn, Detail = "Disabled", Hint = "Turn on Microsoft Vulnerable Driver Blocklist in Core isolation below." }
            : new CheckResult { Name = "Vulnerable driver blocklist", State = CheckState.Pass, Detail = bl == 1 ? "Enabled" : "Windows default" });

        var bad = e.List("badDrivers");
        list.Add(bad.Count > 0
            ? new CheckResult { Name = "Known vulnerable drivers loaded", State = CheckState.Fail, Detail = string.Join("; ", bad),
                Hint = "WinRing0 and similar drivers (ThrottleStop, older LibreHardwareMonitor or FanControl, RGB tools) are on Microsoft's blocklist, and EA Javelin and Vanguard refuse while one is loaded. Close the tool or use a version without it. Restore boot and kernel protection below removes the ones the playbook installed." }
            : new CheckResult { Name = "Known vulnerable drivers loaded", State = CheckState.Pass, Detail = "None found" });

        if (e.Int("rtcUtc") == 1)
            list.Add(new CheckResult { Name = "Hardware clock", State = CheckState.Warn, Detail = "RealTimeIsUniversal = 1 (UTC)",
                Hint = "Only right when Linux is also installed. On a Windows-only PC the clock jumps by your time zone at every boot, and EA app and anticheat sign-ins fail until it syncs. Turn it off with RTC In UTC in ToolBox Extras." });
        var w32 = e.Str("w32time");
        if (!string.IsNullOrEmpty(w32) && !w32.Equals("Running", StringComparison.OrdinalIgnoreCase))
            list.Add(new CheckResult { Name = "Time sync", State = CheckState.Info, Detail = "Windows Time is " + w32, Hint = "It starts when needed. If the clock is wrong, run: w32tm /resync" });

        var eaac = e.Str("eaac");
        if (!string.IsNullOrEmpty(eaac))
            list.Add(new CheckResult { Name = "EA AntiCheat service", State = CheckState.Info, Detail = "Installed (" + eaac + ")", Hint = "It starts with the game, so Stopped is normal." });
        return list;
    }
}
