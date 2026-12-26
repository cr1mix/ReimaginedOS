// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// reimaginedos_toolbox.exe --selftest (TEST VM ONLY, elevated; it refuses to run on a real PC). Exercises every card the way the UI does:
//  - every switch: read the state, flip it, read it again (must have changed, exit code 0), flip it back, read again
//    (must be back where it was);
//  - every mode card: each mode, then the original mode again;
//  - a set of safe, reversible buttons is really run (restore point, process-priority
//    presets with a registry snapshot, DNS flush, app cleaners, browser policies);
//  - every other button: its script must exist, and every .ps1 in the pack must parse.
// Report: %LOCALAPPDATA%\ReimaginedOS ToolBox\selftest.txt (summary and failures first).
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class SelfTest
{
    // buttons that are really run, by card key (section prefix dropped); the rest are checked statically
    private static readonly Dictionary<string, string[]> RunButtons = new(StringComparer.OrdinalIgnoreCase)
    {
        ["System/Restore-Point"] = new[] { "Create", "Disable" },
        ["Power/Preset-Gaming"] = new[] { "*" },
        ["Power/Preset-Balanced"] = new[] { "*" },
        ["Power/Preset-Background"] = new[] { "*" },
        ["Power/Preset-Default"] = new[] { "*" },
        ["Extras/Flush-DNS"] = new[] { "*" },
        ["Apps/Cleaners"] = new[] { "*" },
        ["Apps/Browsers"] = new[] { "*" },
    };

    // switches that are not flipped: they need the internet or download and install software
    private static readonly Dictionary<string, string> NoFlip = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Explorer/Start-Menu-Alternative"] = "installs Open-Shell from the internet",
    };

    private static readonly string[] SnapshotKeys =
    {
        @"HKLM\SYSTEM\CurrentControlSet\Control\PriorityControl",
        @"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile",
    };

    private sealed class Row { public string Result = "PASS"; public string Kind = ""; public string Id = ""; public string Detail = ""; }

    public static int Run(string[] argv)
    {
        if (!IsVirtualMachine()) { Write("The self-test switches every tweak on and off. It only runs in a virtual machine."); return 3; }
        if (!Elevation.IsAdmin) { Write("The self-test needs administrator rights."); return 2; }
        AppSettings.Current.RestorePointBeforeApply = false;   // not saved: only for this run
        AppSettings.Current.SimulationMode = false;
        Catalog.Load();
        var only = argv.SkipWhile(a => a != "--only").Skip(1).FirstOrDefault();
        var rows = RunAsync(only).GetAwaiter().GetResult();

        int fail = rows.Count(r => r.Result == "FAIL"), skip = rows.Count(r => r.Result == "SKIP"), pass = rows.Count(r => r.Result == "PASS");
        var sb = new StringBuilder();
        sb.AppendLine($"ReimaginedOS ToolBox self-test, {DateTime.Now:yyyy-MM-dd HH:mm}, pack {Pack.Hash[..8]}");
        foreach (var k in new[] { "Toggle", "Modes", "Run", "Static", "Parse" })
        {
            var g = rows.Where(r => r.Kind == k).ToList();
            if (g.Count > 0) sb.AppendLine($"  {k,-7} {g.Count(r => r.Result == "PASS"),3} passed  {g.Count(r => r.Result == "FAIL"),3} failed  {g.Count(r => r.Result == "SKIP"),3} skipped");
        }
        sb.AppendLine($"TOTAL {pass} passed, {fail} failed, {skip} skipped");
        sb.AppendLine();
        foreach (var r in rows.Where(r => r.Result != "PASS")) sb.AppendLine($"{r.Result} {r.Kind,-6} {r.Id}: {r.Detail}");
        sb.AppendLine();
        sb.AppendLine("---- every check ----");
        foreach (var r in rows) sb.AppendLine($"{r.Result} {r.Kind,-6} {r.Id}: {r.Detail}");
        Write(sb.ToString());
        return fail == 0 ? 0 : 1;
    }

    private static bool IsVirtualMachine()
    {
        // what the firmware says about itself; no WMI needed
        using var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\BIOS");
        var maker = $"{k?.GetValue("SystemManufacturer")} {k?.GetValue("SystemProductName")}";
        return System.Text.RegularExpressions.Regex.IsMatch(maker, "VMware|VirtualBox|innotek|Virtual Machine|KVM|QEMU|Bochs|Parallels|bhyve", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
    }

    private static void Write(string text)
    {
        Directory.CreateDirectory(AppSettings.Folder);
        File.WriteAllText(Path.Combine(AppSettings.Folder, "selftest.txt"), text);
    }

    private static string Key(TweakItem t) => CardTitles.Key(t.Id);
    private static string Last(string output) => ScriptText.LastLine(output, 110);

    // the script says the card does not apply to this PC (no such hardware, firmware or prerequisite): not a failure
    private static readonly System.Text.RegularExpressions.Regex NotHere = new(@"not supported|not available on this PC|no \w[\w ]{0,40}(found|adapter)|nothing to (change|restore)|needs the \w+ service|\b0 found|: 0 setting|is using the reserved storage", System.Text.RegularExpressions.RegexOptions.IgnoreCase);

    private static async Task<List<Row>> RunAsync(string? only)
    {
        var rows = new List<Row>();
        if (!await Pack.EnsureAsync()) { rows.Add(new Row { Result = "FAIL", Kind = "Static", Id = "pack", Detail = "the scripts could not be unpacked" }); return rows; }
        var items = Catalog.All.Where(t => only == null || t.Id.Contains(only, StringComparison.OrdinalIgnoreCase)).ToList();
        await StatusService.RefreshAsync(items, reuseInFlight: false);

        foreach (var t in items.Where(t => t.Kind == TweakKind.Toggle)) rows.Add(await ToggleAsync(t));
        foreach (var t in items.Where(t => t.Kind == TweakKind.Modes)) rows.Add(await ModesAsync(t));
        foreach (var t in items.Where(t => t.Actions.Count > 0))
        {
            RunButtons.TryGetValue(Key(t), out var run);
            bool snap = Key(t).StartsWith("Power/Preset-", StringComparison.OrdinalIgnoreCase);
            var backup = snap ? await SnapshotAsync() : null;
            // an explicit list runs in its own order (System Restore ends switched off)
            var order = run == null || run.Contains("*") ? t.Actions.ToList()
                : run.Select(l => t.Actions.FirstOrDefault(x => x.Label.Equals(l, StringComparison.OrdinalIgnoreCase))).OfType<ActionItem>()
                     .Concat(t.Actions.Where(x => !run.Contains(x.Label, StringComparer.OrdinalIgnoreCase))).ToList();
            if (run != null && !run.Contains("*"))
                foreach (var label in run.Where(l => !t.Actions.Any(x => x.Label.Equals(l, StringComparison.OrdinalIgnoreCase))))
                    rows.Add(new Row { Result = "FAIL", Kind = "Run", Id = $"{t.Id} > {label}", Detail = "button missing" });
            foreach (var a in order)
            {
                if (t.Kind == TweakKind.Modes && a.Arg != null) continue;   // covered by ModesAsync
                bool doRun = run != null && (run.Contains("*") || run.Contains(a.Label, StringComparer.OrdinalIgnoreCase)) && !a.IsInteractive && !a.IsLink;
                rows.Add(doRun ? await ButtonAsync(t, a) : Static(t, a));
            }
            if (backup != null) await RestoreAsync(backup);
        }
        rows.AddRange(await ParseAllAsync());
        return rows;
    }

    private static async Task<RunResult> ApplyAsync(TweakItem t, bool on) =>
        await ScriptRunner.ApplyScriptAsync(t.ScriptPath!, t.ParamName, on ? "On" : "Off", $"[selftest] {t.Title} -> {(on ? "On" : "Off")}");

    private static async Task<Row> ToggleAsync(TweakItem t)
    {
        var row = new Row { Kind = "Toggle", Id = t.Id };
        if (t.ScriptPath == null || !File.Exists(t.ScriptPath)) { row.Result = "FAIL"; row.Detail = "script missing"; return row; }
        if (t.Status == "unknown" || !t.HasStatus) { row.Result = "FAIL"; row.Detail = "state could not be read"; return row; }
        if (NoFlip.TryGetValue(Key(t), out var why)) { row.Result = "SKIP"; row.Detail = $"state {(t.IsOn ? "on" : "off")}; not flipped: {why}"; return row; }
        var sw = Stopwatch.StartNew();
        bool s0 = t.IsOn;
        var r1 = await ApplyAsync(t, !s0);
        await StatusService.RefreshAsync(new[] { t }, reuseInFlight: false);
        bool s1 = t.IsOn;
        var r2 = await ApplyAsync(t, s0);
        await StatusService.RefreshAsync(new[] { t }, reuseInFlight: false);
        bool s2 = t.IsOn;
        string St(bool b) => b ? "on" : "off";
        row.Detail = $"{St(s0)} -> {St(s1)} (exit {r1.ExitCode}) -> {St(s2)} (exit {r2.ExitCode}), {sw.Elapsed.TotalSeconds:0.0} s";
        if ((s1 == s0 || !r1.Ok) && s2 == s0 && NotHere.IsMatch(r1.Output)) { row.Result = "SKIP"; row.Detail += $"; not applicable on this PC: {Last(r1.Output)}"; return row; }
        if (s1 == s0 || !r1.Ok) { row.Result = "FAIL"; row.Detail += $"; turning {St(!s0)}: {Last(r1.Output)}"; }
        if (row.Result == "PASS" && !r2.Ok && NotHere.IsMatch(r2.Output)) { row.Result = "SKIP"; row.Detail += $"; cannot be turned back on here: {Last(r2.Output)}"; return row; }
        if (s2 != s0 || !r2.Ok) { row.Result = "FAIL"; row.Detail += $"; back to {St(s0)}: {Last(r2.Output)}"; }
        return row;
    }

    private static async Task<Row> ModesAsync(TweakItem t)
    {
        var row = new Row { Kind = "Modes", Id = t.Id };
        if (t.Status == "unknown" || !t.HasStatus) { row.Result = "FAIL"; row.Detail = "mode could not be read"; return row; }
        var orig = t.Status;
        var modes = t.Actions.Where(a => a.Arg != null).ToList();
        var back = modes.FirstOrDefault(a => a.Arg!.Equals(orig, StringComparison.OrdinalIgnoreCase));
        // one-way cards (Defender restore) report what is possible, not a mode that could be put back
        if (back == null) { row.Result = "SKIP"; row.Detail = $"state '{orig}' is not one of its buttons, so it is not run here"; return row; }
        var seen = new List<string>();
        foreach (var a in modes.Where(a => a != back).Append(back))
        {
            var r = await ScriptRunner.ApplyScriptAsync(a.Path, a.ParamName ?? "Mode", a.Arg, $"[selftest] {t.Title} > {a.Label}");
            await StatusService.RefreshAsync(new[] { t }, reuseInFlight: false);
            seen.Add($"{a.Arg}={t.Status}");
            if (!r.Ok || !(t.Status.Equals(a.Arg, StringComparison.OrdinalIgnoreCase) || t.Status.EndsWith(" " + a.Arg, StringComparison.OrdinalIgnoreCase))) { row.Result = "FAIL"; row.Detail += $"[{a.Arg}: exit {r.ExitCode}, read '{t.Status}': {Last(r.Output)}] "; }
        }
        row.Detail = $"from {orig}: {string.Join(", ", seen)} " + row.Detail;
        return row;
    }

    private static async Task<Row> ButtonAsync(TweakItem t, ActionItem a)
    {
        var row = new Row { Kind = "Run", Id = $"{t.Id} > {a.Label}" };
        var sw = Stopwatch.StartNew();
        RunResult r = a.Path.EndsWith(".ps1", StringComparison.OrdinalIgnoreCase)
            ? await ScriptRunner.ApplyScriptAsync(a.Path, a.ParamName ?? "", a.Arg, $"[selftest] {row.Id}")
            : await ScriptRunner.ApplyCmdAsync(a.Path, a.SupportsSilent, $"[selftest] {row.Id}");
        row.Detail = $"exit {r.ExitCode}, {sw.Elapsed.TotalSeconds:0.0} s: {Last(r.Output)}";
        if (!r.Ok) row.Result = "FAIL";
        return row;
    }

    private static Row Static(TweakItem t, ActionItem a)
    {
        var row = new Row { Kind = "Static", Id = $"{t.Id} > {a.Label}" };
        if (a.IsLink)
        {
            bool ok = Uri.TryCreate(a.Path, UriKind.Absolute, out var u) && u.Scheme == Uri.UriSchemeHttps;
            row.Result = ok ? "PASS" : "FAIL"; row.Detail = ok ? "link " + a.Path : "not an https link: " + a.Path;
            return row;
        }
        if (!File.Exists(a.Path)) { row.Result = "FAIL"; row.Detail = "file missing: " + a.Path; return row; }
        // a .cmd that calls a .ps1 next to it: that one must exist too
        if (!a.Path.EndsWith(".ps1", StringComparison.OrdinalIgnoreCase))
        {
            var text = File.ReadAllText(a.Path);
            foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(text, @"%~dp0([^""%\r\n]+\.(?:ps1|exe|nip|reg|cmd|bat))"))
                if (!File.Exists(Path.Combine(Path.GetDirectoryName(a.Path)!, m.Groups[1].Value))) { row.Result = "FAIL"; row.Detail = "calls a missing file: " + m.Groups[1].Value; return row; }
            if (!a.SupportsSilent && !a.IsInteractive) row.Detail = "no /silent: opens a console window; ";
        }
        row.Detail += a.IsInteractive ? "interactive (console), not run" : "not run (reboots, downloads or changes hardware tuning)";
        return row;
    }

    private static async Task<List<Row>> ParseAllAsync()
    {
        var rows = new List<Row>();
        var ps = "$ErrorActionPreference='SilentlyContinue'; Get-ChildItem -LiteralPath '" + Pack.Dir.Replace("'", "''") + "' -Recurse -Filter *.ps1 | ForEach-Object { " +
                 "$e = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$e); " +
                 "if ($e.Count) { 'PARSEFAIL|' + $_.FullName + '|' + $e[0].Message + ' (line ' + $e[0].Extent.StartLineNumber + ')' } else { 'PARSEOK|' + $_.FullName } }";
        var r = await ScriptRunner.ReadPowerShellAsync(ps, 300_000);
        foreach (var line in r.Output.Split('\n').Select(l => l.Trim()))
        {
            var p = line.Split('|');
            if (p.Length < 2 || !p[0].StartsWith("PARSE")) continue;
            var rel = Path.GetRelativePath(Pack.Dir, p[1]);
            rows.Add(p[0] == "PARSEOK" ? new Row { Kind = "Parse", Id = rel, Detail = "parses" } : new Row { Result = "FAIL", Kind = "Parse", Id = rel, Detail = p.Length > 2 ? p[2] : "" });
        }
        if (rows.Count == 0) rows.Add(new Row { Result = "FAIL", Kind = "Parse", Id = "pack", Detail = "no .ps1 parsed: " + Last(r.Output) });
        return rows;
    }

    private static async Task<string> SnapshotAsync()
    {
        var dir = Path.Combine(Path.GetTempPath(), "ros-selftest-" + Guid.NewGuid().ToString("N")[..8]);
        Directory.CreateDirectory(dir);
        for (int i = 0; i < SnapshotKeys.Length; i++)
            await ScriptRunner.ReadPowerShellAsync($"reg.exe export '{SnapshotKeys[i]}' '{Path.Combine(dir, i + ".reg")}' /y | Out-Null");
        return dir;
    }

    private static async Task RestoreAsync(string dir)
    {
        foreach (var f in Directory.GetFiles(dir, "*.reg")) await ScriptRunner.ReadPowerShellAsync($"reg.exe import '{f}' 2>&1 | Out-Null");
        try { Directory.Delete(dir, true); } catch { }
    }
}
