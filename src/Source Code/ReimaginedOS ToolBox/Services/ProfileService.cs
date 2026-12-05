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
    public string? FilePath { get; set; }
    public string Subtitle => BuiltIn ? Description : $"{Toggles.Count} toggles, saved {Created:yyyy-MM-dd HH:mm}";
    public override string ToString() => $"{Name}. {Subtitle}";
}

public sealed record PlanStep(TweakItem Item, bool Target)
{
    public string Title => Item.Title;
    public override string ToString() => $"{Title}. {Detail}";
    public string Detail
    {
        get
        {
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
        return steps;
    }

    public static async Task<int> ApplyAsync(List<PlanStep> steps)
    {
        int ok = 0;
        foreach (var s in steps)
        {
            if (await TweakActions.SetToggleAsync(s.Item, s.Target, confirm: false)) ok++;
        }
        return ok;
    }
}
