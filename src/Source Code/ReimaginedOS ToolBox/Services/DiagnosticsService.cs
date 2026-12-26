// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Microsoft.Win32;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public sealed record DiagnosticsFile(string Name, string Note, string Text)
{
    public override string ToString() => $"{Name}. {Note}";
}

/// <summary>Collects text for support. Every file goes through <see cref="Scrub"/>, and the preview shows exactly what is saved.</summary>
public static class DiagnosticsService
{
    private const int MaxLines = 3000;

    public static async Task<List<DiagnosticsFile>> CollectAsync(bool measureClock)
    {
        await StatusService.EnsureAsync(Catalog.All);
        var list = new List<DiagnosticsFile>();
        void add(string name, string note, string? text)
        {
            if (!string.IsNullOrWhiteSpace(text)) list.Add(new DiagnosticsFile(name, note, Scrub(text)));
        }

        add("summary.txt", "Version, Windows build, hardware", await SummaryAsync());
        add("options.txt", "Options chosen in the wizard", ReadFile(Path.Combine(Paths.ServiceBackup, "options.txt")));
        add("switches.txt", "State of every ToolBox switch", Switches());
        add("checks.txt", "Anticheat and Fortnite checks", await ChecksAsync());
        add("diagnostics.txt", "Power plan, boot values, services", await ScriptAsync(measureClock));
        add("autotune-report.txt", "What the auto-tune did", ReadFile(TuningReport.ReportText));
        add("toolbox-log.txt", "Log of the ToolBox", ReadFile(LogService.FilePath));
        foreach (var f in PlaybookLogs()) add("playbook-" + Path.GetFileName(f), "Log of the playbook", ReadFile(f));
        LogService.Info($"Diagnostics collected: {list.Count} files (not saved yet)");
        return list;
    }

    public static string Save(List<DiagnosticsFile> files)
    {
        var zipPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory), $"ReimaginedOS-Diagnostics-{DateTime.Now:yyyyMMdd-HHmmss}.zip");
        using (var zip = ZipFile.Open(zipPath, ZipArchiveMode.Create))
            foreach (var f in files)
            {
                using var w = new StreamWriter(zip.CreateEntry(f.Name, CompressionLevel.Optimal).Open(), new UTF8Encoding(true));
                w.Write(f.Text.ReplaceLineEndings("\r\n"));
            }
        LogService.Success("Diagnostics saved to " + zipPath);
        return zipPath;
    }

    private static IEnumerable<string> PlaybookLogs()
    {
        foreach (var dir in new[] { Paths.ServiceBackup, TuningReport.DataDir })
        {
            if (!Directory.Exists(dir)) continue;
            string[] files;
            try { files = Directory.GetFiles(dir, "*.log"); } catch { continue; }
            // *.log also matches the binary journals of registry backups (bcd-backup.LOG): text files only
            foreach (var f in files.Where(IsText).OrderBy(x => x).Take(10)) yield return f;
        }
    }

    private static bool IsText(string path)
    {
        try
        {
            using var s = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            var b = new byte[4096];
            int r = s.Read(b, 0, b.Length);
            // UTF-16 text has a byte order mark; any other zero byte means binary
            if (r >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) return true;
            return Array.IndexOf(b, (byte)0, 0, r) < 0;
        }
        catch { return false; }
    }

    private static string? ReadFile(string path)
    {
        try
        {
            if (!File.Exists(path)) return null;
            using var r = new StreamReader(new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete), Encoding.UTF8, true);
            var lines = r.ReadToEnd().Split('\n');
            return lines.Length <= MaxLines ? string.Join("\n", lines) : $"(last {MaxLines} of {lines.Length} lines)\n" + string.Join("\n", lines[^MaxLines..]);
        }
        catch (Exception ex) { return "Could not be read: " + ex.Message; }
    }

    private static async Task<string> SummaryAsync()
    {
        var sb = new StringBuilder();
        sb.AppendLine($"ReimaginedOS ToolBox {typeof(App).Assembly.GetName().Version?.ToString(3)}, pack {Pack.Hash[..8]}, {(Elevation.IsAdmin ? "administrator" : "not administrator: some values are unknown")}");
        sb.AppendLine($"Created {DateTime.Now:yyyy-MM-dd HH:mm}");
        sb.AppendLine($"Windows build {Baseline.WindowsBuild}");
        foreach (var key in new[] { @"SOFTWARE\ReimaginedOS", @"SOFTWARE\ReimaginedOS\State" })
        {
            using var k = Registry.LocalMachine.OpenSubKey(key);
            if (k == null) { sb.AppendLine($"{key}: not on this PC"); continue; }
            foreach (var n in k.GetValueNames().OrderBy(x => x)) sb.AppendLine($"{key.Split('\\')[^1]}\\{n} = {k.GetValue(n)}");
        }
        var pc = await HardwareInfo.SnapshotAsync();
        if (pc.Cpu != null) sb.AppendLine($"Processor: {pc.Cpu.RawName}, {pc.Cpu.Cores} cores, {pc.Cpu.Threads} threads, base {pc.Cpu.BaseMHz} MHz");
        foreach (var g in pc.Gpus) sb.AppendLine($"Graphics: {g.Name}, driver {g.DriverVersion}");
        if (HardwareInfo.ReadMemoryStatus() is { } m) sb.AppendLine($"Memory: {HardwareInfo.Bytes(m.InstalledBytes)}");
        return sb.ToString();
    }

    private static string Switches()
    {
        var sb = new StringBuilder();
        foreach (var t in Catalog.All.Where(t => t.ShowStatus))
            sb.AppendLine($"{t.Id,-46} {(t.HasStatus ? t.Status : "unknown"),-12} {(t.IsChanged ? "changed from the Windows default" : "")}".TrimEnd());
        var changes = Baseline.Changes();
        sb.AppendLine().AppendLine(Baseline.Current == null ? "Changed since apply: nothing recorded" : $"Changed since apply: {changes.Count} (recorded on build {Baseline.Current.Build})");
        foreach (var c in changes) sb.AppendLine($"  {c.Title}: {c.Detail}");
        return sb.ToString();
    }

    private static async Task<string> ChecksAsync()
    {
        if (await SystemProbe.RunAsync() is not { } probe) return "The system state could not be read.";
        var sb = new StringBuilder();
        void write(string title, IEnumerable<CheckResult> checks)
        {
            sb.AppendLine($"== {title} ==");
            foreach (var c in checks) sb.AppendLine($"{c.State,-8} {c.Name}: {c.Detail}");
            sb.AppendLine();
        }
        write("Anticheat check", AnticheatService.Evaluate(probe));
        write("Fortnite / Easy Anti-Cheat", EacService.Evaluate(probe, await Task.Run(EacService.ReadFirmwareMode)));
        return sb.ToString();
    }

    private static async Task<string> ScriptAsync(bool clock)
    {
        if (!await Pack.EnsureAsync()) return "The scripts could not be unpacked.";
        var tmp = Path.Combine(SecureDir.Root, "tmp");
        Directory.CreateDirectory(tmp);
        var file = Path.Combine(tmp, "diag-" + Guid.NewGuid().ToString("N") + ".txt");
        try
        {
            var r = await ScriptRunner.ReadScriptAsync(Pack.DiagnosticsScript, $"-Quiet -OutFile \"{file}\"" + (clock ? "" : " -NoLoad"), 240_000);
            return ReadFile(file) ?? "The diagnostics script wrote nothing: " + ScriptText.LastLine(r.Output);
        }
        finally { try { File.Delete(file); } catch { } }
    }

    // ---- personal data ----

    private static readonly string[] CommonNames = { "user", "admin", "administrator", "public", "default", "windows", "system", "guest", "gamer", "gaming", "owner", "home", "test", "desktop",
        "reimaginedos" };   // a PC named after the product: removing it would blank the product name in every file, and it identifies no one

    private static List<string> Names()
    {
        var n = new List<string> { Environment.UserName, Environment.MachineName, Environment.UserDomainName, Elevation.OtherSignedInUser ?? "" };
        try
        {
            var users = Path.GetDirectoryName(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile));
            if (users != null) n.AddRange(Directory.GetDirectories(users).Select(d => Path.GetFileName(d)));
        }
        catch { }
        try
        {
            using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
            n.Add(k?.GetValue("RegisteredOwner") as string ?? "");
        }
        catch { }
        return n.Select(x => x.Trim()).Where(x => x.Length > 2 && !CommonNames.Contains(x, StringComparer.OrdinalIgnoreCase) && !x.Equals("All Users", StringComparison.OrdinalIgnoreCase) && !x.Equals("Default User", StringComparison.OrdinalIgnoreCase))
            .Distinct(StringComparer.OrdinalIgnoreCase).OrderByDescending(x => x.Length).ToList();
    }

    private static List<string>? _names;

    private static readonly (Regex Rx, string To)[] Patterns =
    {
        (new(@"([A-Za-z]:\\Users\\|/Users/)(?!Public\b|Default\b|All Users\b|<)[^\\/:*?""<>|\r\n]+", RegexOptions.IgnoreCase), "$1<user>"),
        (new(@"\b\d{6}(?:-\d{6}){7}\b"), "<recovery key>"),
        (new(@"\b[A-Z0-9]{5}(?:-[A-Z0-9]{5}){4}\b"), "<product key>"),
        (new(@"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"), "<email>"),
        (new(@"\bS-1-(?:5-21|12-1)-[\d-]+"), "<account id>"),
        (new(@"\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b"), "<network address>"),
        (new(@"(?<![\w:.])(?:[0-9A-Fa-f]{1,4}:){4,7}(?::?[0-9A-Fa-f]{1,4})(?![\w:])|(?<![\w:.])(?:[0-9A-Fa-f]{1,4}:){1,6}:(?:[0-9A-Fa-f]{1,4}(?::[0-9A-Fa-f]{1,4})*)?(?![\w:])"), "<network address>"),
        (new(@"(?<![\d.])(?<!(?:driver|version|build)\s*)(?!0\.0\.0\.0|127\.0\.0\.1)(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?![\d.])", RegexOptions.IgnoreCase), "<network address>"),   // "driver 9.17.11.4" is a version
        (new(@"\b(USBSTOR|SCSI|PCI|USB|HID|BTHENUM|BTHLE|DISPLAY|ACPI|HDAUDIO|SWD)(\\[^\\\s]+)\\[^\s""',;]+", RegexOptions.IgnoreCase), "$1$2\\<id>"),
        (new(@"(serial(?: ?number)?|uuid|asset ?tag|ssid)(\s*[:=]\s*)\S[^\r\n]*", RegexOptions.IgnoreCase), "$1$2<removed>"),
        (new(@"Volume\{[0-9a-fA-F-]{36}\}"), "Volume{<id>}"),
    };

    public static string Scrub(string text)
    {
        foreach (var (rx, to) in Patterns) text = rx.Replace(text, to);
        foreach (var n in _names ??= Names())
            text = Regex.Replace(text, @"(?<!\w)" + Regex.Escape(n) + @"(?!\w)", "<name>", RegexOptions.IgnoreCase);
        return text;
    }
}
