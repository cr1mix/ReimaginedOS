// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace ReimaginedOS.ToolBox.Services;

public enum AppRule { Leave, Slow, Close }

public sealed class AddedGame { public string Name { get; set; } = ""; public string Exe { get; set; } = ""; }

public sealed class PlayedSession
{
    public string GameId { get; set; } = "";
    public string Game { get; set; } = "";
    public DateTime Started { get; set; }
    public int Seconds { get; set; }
    public int? Fps { get; set; }
    public int? FpsLow { get; set; }
    public List<int>? FpsGraph { get; set; }
    public int? CpuAvg { get; set; }
    public int? GpuAvg { get; set; }
    public int? GpuTempMax { get; set; }
    public int? PingAvg { get; set; }
    public int? PingMax { get; set; }
    public int? MemoryMax { get; set; }
    public int Slowed { get; set; }
    public int Closed { get; set; }
}

/// <summary>The user's games, background app choices and past sessions (games.json in the settings folder).</summary>
public sealed class GameStore
{
    public List<AddedGame> Added { get; set; } = new();
    public Dictionary<string, AppRule> Rules { get; set; } = new();
    public List<PlayedSession> Sessions { get; set; } = new();

    private static GameStore? _current;
    private static readonly object _lock = new();
    private static string FilePath => Path.Combine(AppSettings.Folder, "games.json");
    public static GameStore Current { get { lock (_lock) return _current ??= Load(); } }

    private static GameStore Load()
    {
        try { if (File.Exists(FilePath)) return JsonSerializer.Deserialize<GameStore>(File.ReadAllText(FilePath)) ?? new(); }
        catch (Exception ex) { LogService.Warn("Games: saved choices could not be read: " + ex.Message); }
        return new();
    }

    public void Save()
    {
        try
        {
            lock (_lock)
            {
                Directory.CreateDirectory(AppSettings.Folder);
                File.WriteAllText(FilePath, JsonSerializer.Serialize(this, new JsonSerializerOptions { WriteIndented = true }));
            }
        }
        catch (Exception ex) { LogService.Error("Games: choices not saved: " + ex.Message); }
    }

    /// <summary>Programs that only work in the background are slowed unless the user chose otherwise. Everything else is left alone.</summary>
    private static readonly HashSet<string> SlowByDefault = new(StringComparer.OrdinalIgnoreCase)
    { "OneDrive.exe", "ms-teams.exe", "Teams.exe", "Dropbox.exe", "GoogleDriveFS.exe", "PhoneExperienceHost.exe", "Widgets.exe", "Creative Cloud.exe", "CCXProcess.exe", "AdobeIPCBroker.exe" };

    public AppRule RuleFor(string exe)
    {
        lock (_lock) return Rules.TryGetValue(exe.ToLowerInvariant(), out var r) ? r : SlowByDefault.Contains(exe) ? AppRule.Slow : AppRule.Leave;
    }

    public void SetRule(string exe, AppRule rule) { lock (_lock) Rules[exe.ToLowerInvariant()] = rule; Save(); }

    public void AddSession(PlayedSession s)
    {
        lock (_lock) { Sessions.Insert(0, s); if (Sessions.Count > 200) Sessions.RemoveRange(200, Sessions.Count - 200); }
        Save();
    }

    /// <summary>The session of the same game before this one that also has an FPS figure.</summary>
    public PlayedSession? Before(PlayedSession s) { lock (_lock) return Sessions.FirstOrDefault(x => x.GameId == s.GameId && x.Started < s.Started && x.Fps != null); }

    public TimeSpan PlayedFor(string gameId) { lock (_lock) return TimeSpan.FromSeconds(Sessions.Where(s => s.GameId == gameId).Sum(s => (long)s.Seconds)); }
}
