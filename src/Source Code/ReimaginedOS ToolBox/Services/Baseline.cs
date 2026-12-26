// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.Win32;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class Baseline
{
    public sealed class Data
    {
        public string AppliedAt { get; set; } = "";
        public string Build { get; set; } = "";
        public DateTime Recorded { get; set; }
        public Dictionary<string, bool> Toggles { get; set; } = new();
    }

    private static string FilePath => Path.Combine(AppSettings.Folder, "applied-state.json");
    private static readonly object _lock = new();
    private static Data? _data;
    private static Dictionary<string, bool>? _before;
    private static int _generation;

    public static Data? Current { get { lock (_lock) return _data ??= Load(); } }

    public static string WindowsBuild
    {
        get
        {
            using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
            return $"{k?.GetValue("CurrentBuildNumber")}.{k?.GetValue("UBR")}";
        }
    }

    private static string AppliedAt
    {
        get { using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\ReimaginedOS"); return k?.GetValue("AppliedAt") as string ?? ""; }
    }

    private static Data? Load()
    {
        try { return File.Exists(FilePath) ? JsonSerializer.Deserialize<Data>(File.ReadAllText(FilePath)) : null; }
        catch (Exception ex) { LogService.Warn("The recorded tweak state is unreadable: " + ex.Message); return null; }
    }

    private static void Save()
    {
        if (AppSettings.Current.SimulationMode || _data == null) return;
        try
        {
            Directory.CreateDirectory(AppSettings.Folder);
            File.WriteAllText(FilePath, JsonSerializer.Serialize(_data, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch (Exception ex) { LogService.Warn("The tweak state could not be recorded: " + ex.Message); }
    }

    private static bool Known(TweakItem t) => t.IsToggle && t.HasStatus && t.Status != "unknown" && !t.Simulated;

    private static Dictionary<string, bool> Snapshot() =>
        Catalog.All.Where(Known).GroupBy(t => t.Id, StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => g.First().IsOn, StringComparer.OrdinalIgnoreCase);

    public static async Task EnsureAsync()
    {
        await StatusService.EnsureAsync(Catalog.All);
        if (!Elevation.IsAdmin || AppSettings.Current.SimulationMode) return;
        var cur = Current;
        if (cur == null || cur.AppliedAt != AppliedAt) { Record(); return; }
        lock (_lock)
        {
            int added = 0;
            foreach (var (id, on) in Snapshot()) if (cur.Toggles.TryAdd(id, on)) added++;
            if (added > 0) Save();
        }
    }

    public static void Record()
    {
        lock (_lock)
        {
            _data = new Data { AppliedAt = AppliedAt, Build = WindowsBuild, Recorded = DateTime.Now, Toggles = Snapshot() };
            Save();
            LogService.Info($"Recorded the state of {_data.Toggles.Count} switches (Windows {_data.Build})");
        }
    }

    public static List<Change> Changes()
    {
        var cur = Current;
        if (cur == null) return new();
        return Catalog.All.Where(Known).Where(t => cur.Toggles.TryGetValue(t.Id, out var was) && was != t.IsOn)
            .Select(t => new Change(t, cur.Toggles[t.Id])).OrderByDescending(c => c.Reset).ThenBy(c => c.Item.CategoryName).ThenBy(c => c.Title).ToList();
    }

    public static void Accept(IEnumerable<Change> changes)
    {
        lock (_lock)
        {
            if (Current == null) return;
            foreach (var c in changes) _data!.Toggles[c.Item.Id] = c.Item.IsOn;
            Save();
        }
    }

    public static void BeforeChange()
    {
        if (AppSettings.Current.SimulationMode) return;
        lock (_lock) { _generation++; _before ??= Snapshot(); }
    }

    public static async void AfterChange()
    {
        if (AppSettings.Current.SimulationMode) return;
        int mine;
        lock (_lock) mine = _generation;
        try
        {
            await Task.Delay(2000);
            if (Superseded(mine)) return;
            await StatusService.RefreshAsync(Catalog.All, reuseInFlight: false);
            if (Superseded(mine)) return;
            lock (_lock)
            {
                var before = _before;
                _before = null;
                if (Current == null || before == null) return;
                foreach (var (id, on) in Snapshot())
                    if (before.TryGetValue(id, out var was) && was != on) _data!.Toggles[id] = on;
                Save();
            }
        }
        catch (Exception ex) { LogService.Warn("The tweak state could not be updated: " + ex.Message); }
    }

    private static bool Superseded(int mine) { lock (_lock) return mine != _generation || ScriptRunner.IsApplying; }

    public static int RecordFromTask()
    {
        if (!Elevation.IsAdmin) return 5;
        Catalog.Load();
        StatusService.RefreshAsync(Catalog.All).GetAwaiter().GetResult();
        if (Pack.EnsureAsync().GetAwaiter().GetResult())
            ScriptRunner.ReadScriptAsync(Pack.MeasureScript, "-Key After", 60_000).GetAwaiter().GetResult();
        if (Snapshot().Count == 0) return 1;
        Record();
        try
        {
            using var p = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "schtasks.exe"), "/Delete /TN \"ReimaginedOS Record State\" /F") { UseShellExecute = false, CreateNoWindow = true });
            p?.WaitForExit(15_000);
        }
        catch { }
        return 0;
    }
}

public sealed record Change(TweakItem Item, bool Was)
{
    public bool Reset => Item.DefaultIsOn is bool d && Item.IsOn == d;
    public string Title => Item.Title;
    public string Detail => $"{Item.CategoryName}. Was {(Was ? "on" : "off")}, now {(Item.IsOn ? "on" : "off")}{(Reset ? " (Windows default)" : "")}.";
    public override string ToString() => $"{Title}. {Detail}";
}
