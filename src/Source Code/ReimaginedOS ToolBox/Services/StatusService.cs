// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static partial class StatusService
{
    [GeneratedRegex(@"DET\|([^|]*)\|(.+)$")]
    private static partial Regex DetRx();

    private static readonly Dictionary<TweakItem, Task> _inFlight = new();
    private static readonly object _lock = new();
    private static Task? _warm;

    private static int Workers => Math.Clamp(Environment.ProcessorCount / 2, 2, 6);

    public static Task WarmUpAsync() => _warm ??= RefreshAsync(Catalog.All);

    public static void Reset() => _warm = null;

    public static Task EnsureAsync(IEnumerable<TweakItem> items) => RefreshAsync(items.Where(i => !i.HasStatus), reuseInFlight: true);

    public static async Task RefreshAsync(IEnumerable<TweakItem> items, bool reuseInFlight = true)
    {
        var wanted = items.Where(i => i.ScriptPath != null && (i.Kind == TweakKind.Toggle || i.Kind == TweakKind.Modes)).Distinct().ToList();
        if (wanted.Count == 0) return;

        var waitFor = new List<Task>();
        var mine = new List<TweakItem>();
        lock (_lock)
        {
            foreach (var i in wanted)
            {
                if (reuseInFlight && _inFlight.TryGetValue(i, out var t)) waitFor.Add(t);
                else mine.Add(i);
            }
            if (mine.Count > 0)
            {
                var job = ReadAsync(mine);
                foreach (var i in mine) _inFlight[i] = job;
                waitFor.Add(job);
            }
        }
        await Task.WhenAll(waitFor);
    }

    private static async Task ReadAsync(List<TweakItem> list)
    {
        foreach (var i in list) i.IsReading = true;
        var sw = Stopwatch.StartNew();
        try
        {
            var native = list.Where(NativeStatus.CanRead).ToList();
            var fallback = new List<TweakItem>(list.Where(i => !NativeStatus.CanRead(i)));
            var jobs = new List<Task>
            {
                Task.Run(() => { foreach (var i in native.Where(i => !NativeStatus.IsSlow(i))) ReadNative(i, fallback); }),
            };
            jobs.AddRange(native.Where(NativeStatus.IsSlow).Select(i => Task.Run(() => ReadNative(i, fallback))));
            await Task.WhenAll(jobs);

            int scripted;
            lock (fallback) scripted = fallback.Count;
            if (scripted > 0) await ReadScriptsAsync(fallback);
            if (list.Count > 3) LogService.Info($"Status: {list.Count} tweaks read in {sw.ElapsedMilliseconds} ms ({list.Count - scripted} native, {scripted} by script)");
        }
        finally
        {
            lock (_lock) foreach (var i in list) _inFlight.Remove(i);
            foreach (var i in list) i.IsReading = false;
        }
    }

    private static void ReadNative(TweakItem item, List<TweakItem> fallback)
    {
        var v = NativeStatus.Read(item);
        if (v == null) { lock (fallback) fallback.Add(item); return; }
        Apply(item, v);
        item.IsReading = false;
    }

    private static void Apply(TweakItem item, string val)
    {
        item.Simulated = false;
        item.IsOn = val.Equals("on", StringComparison.OrdinalIgnoreCase);
        item.Status = val;
    }

    private static async Task ReadScriptsAsync(List<TweakItem> list)
    {
        if (!await Pack.EnsureAsync()) { foreach (var i in list) i.Status = "unknown"; return; }
        int workers = Math.Min(Workers, Math.Max(1, list.Count / 8));
        var chunks = Enumerable.Range(0, workers).Select(w => list.Where((_, idx) => idx % workers == w).ToList()).Where(c => c.Count > 0).ToList();
        await Task.WhenAll(chunks.Select(c => ReadChunkAsync(c)));
    }

    private static async Task<Dictionary<TweakItem, string>> ReadChunkAsync(List<TweakItem> list, bool apply = true)
    {
        var values = new Dictionary<TweakItem, string>();
        var sb = new StringBuilder("$ErrorActionPreference='SilentlyContinue'; $ProgressPreference='SilentlyContinue'\n");
        for (int n = 0; n < list.Count; n++)
        {
            var p = list[n].ScriptPath!.Replace("'", "''");
            sb.Append($"try {{ $o = (& '{p}' -{list[n].ParamName} Status 2>$null | Out-String) }} catch {{ $o = '' }}; '@@{n}@@' + ($o -replace '\\r?\\n',' ')\n");
        }

        var r = await ScriptRunner.ReadPowerShellAsync(sb.ToString(), 180_000);
        var found = new HashSet<int>();
        foreach (var line in r.Output.Split('\n'))
        {
            var t = line.Trim();
            if (!t.StartsWith("@@")) continue;
            var end = t.IndexOf("@@", 2);
            if (end < 0 || !int.TryParse(t[2..end], out var idx) || idx >= list.Count) continue;
            var m = DetRx().Match(t[(end + 2)..].Trim());
            var item = list[idx];
            found.Add(idx);
            var val = m.Success ? Regex.Replace(m.Groups[2].Value.Trim(), @"\s+", " ") : "unknown";
            values[item] = val;
            if (!apply) continue;
            if (m.Success) Apply(item, val); else item.Status = "unknown";
        }
        for (int n = 0; n < list.Count; n++)
            if (!found.Contains(n)) { values[list[n]] = "unknown"; if (apply) list[n].Status = "unknown"; }
        if (r.TimedOut) LogService.Warn("Status read timed out - some states are unknown");
        return values;
    }

    public static async Task<string> VerifyAsync()
    {
        var items = Catalog.All.Where(i => i.ScriptPath != null && i.Kind is TweakKind.Toggle or TweakKind.Modes).ToList();
        var sw = Stopwatch.StartNew();
        var native = items.ToDictionary(i => i, i => NativeStatus.Read(i) ?? "(script)");
        var nativeMs = sw.ElapsedMilliseconds;
        if (!await Pack.EnsureAsync()) return "The scripts could not be unpacked.";
        sw.Restart();
        var chunks = Enumerable.Range(0, Workers).Select(w => items.Where((_, idx) => idx % Workers == w).ToList()).Where(c => c.Count > 0);
        var script = (await Task.WhenAll(chunks.Select(c => ReadChunkAsync(c, apply: false)))).SelectMany(d => d).ToDictionary(p => p.Key, p => p.Value);
        var scriptMs = sw.ElapsedMilliseconds;

        var sb = new StringBuilder();
        sb.AppendLine($"ReimaginedOS ToolBox status check, {DateTime.Now:yyyy-MM-dd HH:mm}, {(Elevation.IsAdmin ? "administrator" : "not administrator")}, pack {Pack.Hash[..8]}");
        sb.AppendLine($"Native: {nativeMs} ms. Scripts: {scriptMs} ms.");
        int diff = 0;
        foreach (var i in items)
        {
            var n = native[i];
            var s = script.GetValueOrDefault(i, "unknown");
            var same = n == "(script)" || string.Equals(n, s, StringComparison.OrdinalIgnoreCase);
            if (!same) diff++;
            sb.AppendLine($"{(same ? "same" : "DIFF")}  {i.Id,-45} native={n,-12} script={s}");
        }
        sb.Insert(0, diff == 0 ? $"All {items.Count} states match.\r\n" : $"{diff} of {items.Count} states differ.\r\n");
        return sb.ToString();
    }
}
