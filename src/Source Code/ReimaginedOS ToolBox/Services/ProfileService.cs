// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public sealed class Profile
{
    public string Name { get; set; } = "";
    public string Description { get; set; } = "";
    public DateTime Created { get; set; } = DateTime.Now;
    public Dictionary<string, bool> Toggles { get; set; } = new();
    public bool BuiltIn { get; set; }
    /// <summary>Buttons the profile runs after its toggles, as "card id|button". Built-in profiles only.</summary>
    [System.Text.Json.Serialization.JsonIgnore] public string[] Runs { get; set; } = Array.Empty<string>();
    public string? FilePath { get; set; }
    /// <summary>Shorter text for the list; the full description shows next to it.</summary>
    [System.Text.Json.Serialization.JsonIgnore] public string Brief { get; set; } = "";
    public string Subtitle => BuiltIn ? (Brief.Length > 0 ? Brief : Description) : $"{Toggles.Count} toggles, saved {Created:yyyy-MM-dd HH:mm}";
    public override string ToString() => $"{Name}. {Subtitle}";
}

public sealed record PlanStep(TweakItem Item, bool Target, ActionItem? Action = null)
{
    public string Title => Action == null ? Item.Title : $"{Item.Title}: {Action.Label}";
    public override string ToString() => $"{Title}. {Detail}";
    public string Detail
    {
        get
        {
            if (Action != null) return $"{Item.CategoryName}. {Item.Description}";
            var side = Target ? Item.OnText : Item.OffText;
            var turn = Target ? "Turn on" : "Turn off";
            if (Item.DefaultIsOn is bool d) turn += d == Target ? " (Windows default)" : "";
            return $"{Item.CategoryName}. {turn}" + (string.IsNullOrWhiteSpace(side) ? "" : ": " + side.TrimEnd('.'));
        }
    }
}

public static class ProfileService
{
    private static readonly JsonSerializerOptions Json = new() { WriteIndented = true };

    public static IEnumerable<Profile> BuiltIns()
    {
        var known = Catalog.All.Where(t => t.IsToggle && t.DefaultIsOn.HasValue).ToList();
        Profile tweaked(string name, string desc, params string[] catKeys) => new()
        {
            Name = name, Description = desc, BuiltIn = true,
            Toggles = known.Where(t => catKeys.Any(k => t.CategoryKey.EndsWith(k, StringComparison.OrdinalIgnoreCase)) && t.Risk <= Risk.Medium)
                           .ToDictionary(t => t.Id, t => !t.DefaultIsOn!.Value),
        };
        yield return tweaked("Gaming pack", "Gaming toggles changed from the Windows default. Low and medium risk only.", "-Gaming");
        yield return tweaked("Privacy pack", "Privacy and telemetry toggles changed from the Windows default. Low and medium risk only.", "-Privacy", "-Telemetry");
        yield return new Profile
        {
            Name = "Competitive", BuiltIn = true, Brief = "Low latency without touching anything anticheats check.",
            Description = "Low input and network latency for competitive games: Game Mode, GPU scheduling, game priority, timer resolution, no mouse acceleration, no background recording, no power saving on wired network"
                        + (OnBatteryPc ? "" : " and USB") + " devices. It leaves alone what Fortnite, Valorant, FACEIT and EA Javelin check: Secure Boot, TPM, virtualization-based security, Memory integrity, the hypervisor, DEP, CPU mitigations, Defender and Windows Update. The processor's boost, parking and idle settings also stay as they are.",
            Toggles = Competitive.Where(c => !(OnBatteryPc && c.Id == "3-Gaming/Input-Latency-Pack")).ToDictionary(c => c.Id, c => c.On),
        };
        yield return new Profile
        {
            Name = "Baremetal", BuiltIn = true, Brief = "Not for beginners. The fewest background services.",
            Description = "Not for beginners. Runs the Baremetal service preset plus the low-risk privacy, telemetry and gaming toggles. Services you use now (Windows Hello PIN, fingerprint or face, smart cards, paired Bluetooth devices, printers, network drives, VPNs) are detected and kept. Undo: pick a lighter service preset, or Restore default services under Tuning & Recovery.",
            Toggles = known.Where(t => new[] { "-Gaming", "-Privacy", "-Telemetry" }.Any(k => t.CategoryKey.EndsWith(k, StringComparison.OrdinalIgnoreCase)) && t.Risk == Risk.Low && !t.HasAnticheatNote)
                           .ToDictionary(t => t.Id, t => !t.DefaultIsOn!.Value),
            Runs = new[] { "12-Services/Service-Presets|Baremetal" },
        };
        yield return new Profile
        {
            Name = "Anticheat-safe", BuiltIn = true,
            Description = "Every high-risk or anticheat-flagged toggle back to the Windows default, such as idle states and the Downfall and Spectre mitigations.",
            Toggles = known.Where(t => t.HasAnticheatNote || t.Risk >= Risk.High).ToDictionary(t => t.Id, t => t.DefaultIsOn!.Value),
        };
        yield return new Profile
        {
            Name = "Windows defaults", BuiltIn = true,
            Description = "Every toggle with a known Windows default goes back to it. Others are left alone.",
            Toggles = known.ToDictionary(t => t.Id, t => t.DefaultIsOn!.Value),
        };
    }

    // On and Off are the sides of the cards: Game DVR "on" means background recording is off
    private static readonly (string Id, bool On)[] Competitive =
    {
        ("1-CPU/Background-Apps", false), ("1-CPU/NVMe-Performance", true), ("1-CPU/Power-Throttling", true), ("1-CPU/Timer-Resolution", true),
        ("2-GPU/Gpu-Scheduling", true),
        ("3-Gaming/Game-DVR", true), ("3-Gaming/Game-Mode", true), ("3-Gaming/Games-Task-Priority", true), ("3-Gaming/Input-Latency-Pack", true),
        ("3-Gaming/Per-Game-Boost", true), ("3-Gaming/Pointer-Precision", false), ("3-Gaming/System-Responsiveness-10", true),
        ("4-Network/Delivery-Optimization-P2P", false), ("4-Network/NIC-Green-Ethernet", true), ("7-Windows/Sticky-Keys-Prompt", true),
    };

    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    private struct PowerStatus { public byte AcLine, BatteryFlag, BatteryPercent, SystemFlag; public int LifeTime, FullLifeTime; }
    [System.Runtime.InteropServices.DllImport("kernel32.dll")] private static extern bool GetSystemPowerStatus(out PowerStatus s);

    // 128 = no battery, 255 = unknown
    private static bool OnBatteryPc { get; } = GetSystemPowerStatus(out var s) && s.BatteryFlag != 255 && (s.BatteryFlag & 128) == 0;

    public static List<Profile> Saved()
    {
        var list = new List<Profile>();
        if (!Directory.Exists(Paths.ProfilesFolder)) return list;
        foreach (var f in Directory.GetFiles(Paths.ProfilesFolder, "*.json").OrderBy(x => x))
        {
            try
            {
                var p = JsonSerializer.Deserialize<Profile>(File.ReadAllText(f));
                if (p == null) continue;
                p.Toggles ??= new();
                p.FilePath = f; p.BuiltIn = false;
                if (string.IsNullOrWhiteSpace(p.Name)) p.Name = Path.GetFileNameWithoutExtension(f);
                list.Add(p);
            }
            catch (Exception ex) { LogService.Warn($"Profile {Path.GetFileName(f)} unreadable: {ex.Message}"); }
        }
        return list;
    }

    private static readonly string[] Reserved =
    {
        "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
        "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
    };

    public static string FileFor(string name)
    {
        var safe = string.Concat(name.Trim().Select(c => Path.GetInvalidFileNameChars().Contains(c) ? '_' : c)).TrimEnd('.', ' ');
        if (safe.Length == 0) safe = "Profile";
        if (Reserved.Contains(safe.Split('.')[0], StringComparer.OrdinalIgnoreCase)) safe = "_" + safe;
        if (safe.Length > 80) safe = safe[..80];
        return Path.Combine(Paths.ProfilesFolder, safe + ".json");
    }

    public static Profile SaveCurrent(string name)
    {
        var p = new Profile
        {
            Name = name.Trim(), Created = DateTime.Now,
            Toggles = Catalog.All.Where(t => t.IsToggle && t.HasStatus && t.Status != "unknown")
                                 .GroupBy(t => t.Id, StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First().IsOn),
        };
        Directory.CreateDirectory(Paths.ProfilesFolder);
        p.FilePath = FileFor(name);
        File.WriteAllText(p.FilePath, JsonSerializer.Serialize(p, Json));
        LogService.Success($"Profile '{p.Name}' saved ({p.Toggles.Count} toggles) to {p.FilePath}");
        return p;
    }

    public static List<PlanStep> Plan(Profile p)
    {
        var byId = Catalog.All.Where(t => t.IsToggle).ToDictionary(t => t.Id, StringComparer.OrdinalIgnoreCase);
        var steps = new List<PlanStep>();
        foreach (var (id, want) in p.Toggles)
            if (byId.TryGetValue(id, out var t) && t.HasStatus && t.Status != "unknown" && t.IsOn != want) steps.Add(new PlanStep(t, want));
        foreach (var run in p.Runs)
        {
            var parts = run.Split('|');
            var card = Catalog.All.FirstOrDefault(t => t.Id.Equals(parts[0], StringComparison.OrdinalIgnoreCase));
            var action = card?.Actions.FirstOrDefault(a => a.Label.Equals(parts[1], StringComparison.OrdinalIgnoreCase));
            if (card != null && action != null) steps.Add(new PlanStep(card, true, action));
        }
        return steps;
    }

    public static async Task<int> ApplyAsync(List<PlanStep> steps)
    {
        int ok = 0;
        foreach (var s in steps)
        {
            if (s.Action != null ? await TweakActions.RunStepAsync(s.Action) : await TweakActions.SetToggleAsync(s.Item, s.Target, confirm: false)) ok++;
        }
        return ok;
    }
}
