// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Cleanup: measures and deletes leftover files. Links to other folders are never followed.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public sealed class CleanItem : Observable
{
    public required string Key { get; init; }
    public required string Title { get; init; }
    public required string Detail { get; init; }
    public required string Glyph { get; init; }
    public string[] Paths { get; init; } = Array.Empty<string>();
    public int MinAgeDays { get; init; }
    public bool Recommended { get; init; } = true;
    public long Bytes { get; set; }
    public int Files { get; set; }
    /// <summary>The largest folders, so nobody deletes their own work by accident.</summary>
    public string Biggest { get; set; } = "";
    public string? Folder => Key == "bin" ? "shell:RecycleBinFolder" : Array.Find(Paths, Directory.Exists);
}

public static class CleanupService
{
    private static string Local => Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    private static string Windows => Environment.GetFolderPath(Environment.SpecialFolder.Windows);
    private static string Common => Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData);

    public static List<CleanItem> Items() => new()
    {
        new() { Key = "temp", Glyph = "\uE8B7", Title = "Your temporary files", Detail = "Leftovers of programs, older than a week.", MinAgeDays = 7, Paths = new[] { Path.Combine(Local, "Temp") } },
        new() { Key = "wintemp", Glyph = "\uE7F8", Title = "Windows temporary files", Detail = "Leftovers of installers and services, older than a week.", MinAgeDays = 7, Paths = new[] { Path.Combine(Windows, "Temp") } },
        new() { Key = "reports", Glyph = "\uEBE8", Title = "Crash dumps and error reports", Detail = "Keep them if you are looking for the cause of a crash or blue screen.", Paths = new[]
            { Path.Combine(Local, "CrashDumps"), Path.Combine(Local, @"Microsoft\Windows\WER"), Path.Combine(Common, @"Microsoft\Windows\WER\ReportArchive"), Path.Combine(Common, @"Microsoft\Windows\WER\ReportQueue"), Path.Combine(Windows, "Minidump"), Path.Combine(Windows, "MEMORY.DMP") } },
        new() { Key = "updates", Glyph = "\uE896", Title = "Old Windows Update downloads", Detail = "Older than 30 days. Windows downloads one again if it still needs it.", MinAgeDays = 30, Paths = new[] { Path.Combine(Windows, @"SoftwareDistribution\Download") } },
        new() { Key = "bin", Glyph = "\uE74D", Title = "Recycle Bin", Detail = "Everything you deleted, on all drives. Look inside first.", Recommended = false },
        new() { Key = "shaders", Glyph = "\uE7FC", Title = "Shader caches", Detail = "Only for graphics glitches or after a new graphics card. Games stutter until the cache is built again.", Recommended = false, Paths = new[]
            { Path.Combine(Local, @"NVIDIA\DXCache"), Path.Combine(Local, @"NVIDIA\GLCache"), Path.Combine(Local, @"AMD\DxCache"), Path.Combine(Local, @"AMD\DxcCache"), Path.Combine(Local, @"AMD\GLCache"), Path.Combine(Local, @"Intel\ShaderCache"), Path.Combine(Local, "D3DSCache") } },
    };

    // the playbook, AME and a running ToolBox keep files in the temporary folder
    private static bool Skip(string top) => top.StartsWith("AME", StringComparison.OrdinalIgnoreCase) || top.StartsWith("ReimaginedOS", StringComparison.OrdinalIgnoreCase);

    private static IEnumerable<FileInfo> FilesOf(CleanItem c)
    {
        var limit = DateTime.UtcNow.AddDays(-c.MinAgeDays);
        var opt = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
        foreach (var path in c.Paths)
        {
            if (File.Exists(path)) { yield return new FileInfo(path); continue; }
            var root = new DirectoryInfo(path);
            if (!root.Exists || (root.Attributes & FileAttributes.ReparsePoint) != 0) continue;
            foreach (var f in root.EnumerateFiles("*", opt))
            {
                if (c.Key is "temp" or "wintemp" && Skip(Path.GetRelativePath(path, f.FullName).Split('\\')[0])) continue;
                DateTime at;
                try { at = f.LastWriteTimeUtc > f.CreationTimeUtc ? f.LastWriteTimeUtc : f.CreationTimeUtc; } catch { continue; }
                if (c.MinAgeDays == 0 || at < limit) yield return f;
            }
        }
    }

    public static Task MeasureAsync(IEnumerable<CleanItem> items) => Task.Run(() =>
    {
        foreach (var c in items)
        {
            long bytes = 0; int files = 0;
            var top = new Dictionary<string, long>(StringComparer.OrdinalIgnoreCase);
            try
            {
                if (c.Key == "bin") (bytes, files) = Bin();
                else foreach (var f in FilesOf(c)) 
                {
                    try
                    {
                        bytes += f.Length; files++;
                        if (c.Key is not ("temp" or "wintemp")) continue;
                        var name = Path.GetRelativePath(c.Paths[0], f.FullName).Split('\\')[0];
                        top[name] = top.GetValueOrDefault(name) + f.Length;
                    }
                    catch { }
                }
            }
            catch (Exception ex) { LogService.Warn($"Cleanup: {c.Title}: {ex.Message}"); }
            c.Bytes = bytes; c.Files = files;
            c.Biggest = string.Join(", ", top.Where(x => x.Value > 200L << 20).OrderByDescending(x => x.Value).Take(3).Select(x => $"{x.Key} ({HardwareInfo.Bytes(x.Value)})"));
        }
    });

    /// <summary>Returns the bytes that are really gone. Files in use stay.</summary>
    public static Task<long> CleanAsync(IEnumerable<CleanItem> items) => Task.Run(() =>
    {
        long freed = 0;
        foreach (var c in items)
        {
            if (AppSettings.Current.SimulationMode) { LogService.Info($"[SIM] Cleanup: would delete {c.Files} files ({HardwareInfo.Bytes(c.Bytes)}) from {c.Title}"); continue; }
            long gone = 0; int kept = 0;
            try
            {
                if (c.Key == "bin")
                {
                    if (c.Files > 0 && SHEmptyRecycleBinW(IntPtr.Zero, null, 7) == 0) gone = Math.Max(0, c.Bytes - Bin().Bytes);
                }
                else
                {
                    foreach (var f in FilesOf(c).ToList())
                    {
                        try
                        {
                            long n = f.Length;
                            if ((f.Attributes & FileAttributes.ReadOnly) != 0) f.Attributes &= ~FileAttributes.ReadOnly;
                            f.Delete();
                            gone += n;
                        }
                        catch { kept++; }
                    }
                    foreach (var p in c.Paths) RemoveEmpty(p, c);
                }
            }
            catch (Exception ex) { LogService.Warn($"Cleanup: {c.Title}: {ex.Message}"); }
            freed += gone;
            LogService.Info($"Cleanup: {c.Title}: {HardwareInfo.Bytes(gone)} freed{(kept > 0 ? $", {kept} files are in use and stay" : "")}");
        }
        return freed;
    });

    private static void RemoveEmpty(string root, CleanItem c)
    {
        if (!Directory.Exists(root)) return;
        var opt = new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
        var limit = DateTime.UtcNow.AddDays(-Math.Max(1, c.MinAgeDays));
        foreach (var d in new DirectoryInfo(root).EnumerateDirectories("*", opt).OrderByDescending(d => d.FullName.Length).ToList())
        {
            try { if (d.CreationTimeUtc < limit && !Skip(Path.GetRelativePath(root, d.FullName).Split('\\')[0]) && !d.EnumerateFileSystemInfos().Any()) d.Delete(); } catch { }
        }
    }

    [StructLayout(LayoutKind.Sequential)] private struct BinInfo { public int Size; public long Bytes, Items; }
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern int SHQueryRecycleBinW(string? root, ref BinInfo info);
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)] private static extern int SHEmptyRecycleBinW(IntPtr w, string? root, uint flags);

    private static (long Bytes, int Items) Bin()
    {
        var i = new BinInfo { Size = Marshal.SizeOf<BinInfo>() };
        return SHQueryRecycleBinW(null, ref i) == 0 ? (i.Bytes, (int)i.Items) : (0, 0);
    }
}
