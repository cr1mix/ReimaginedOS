// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

internal sealed record PackAction(string Label, string Path, string? Arg, string? Param, bool Silent, bool Console, bool Link);

internal sealed record PackFeature(string Id, string Title, string Folder, TweakKind Kind, string? Script, string Param,
    string OnText, string OffText, bool? DefaultIsOn, string? StatusHash, PackAction[] Actions);

internal sealed record PackSection(string Key, string Name, PackFeature[] Items);

public static class Pack
{
    private static Task<bool>? _ready;
    private static readonly object _lock = new();

    public static string Hash => PackCatalog.Hash;
    public static string Dir => Path.Combine(SecureDir.Root, "Scripts");
    public static string KernelProtectionScript => PathOf("Extras/restore-kernel-protection.ps1");
    public static string DiagnosticsScript => PathOf("Extras/Collect-0.3-Diagnostics.ps1");
    public static string MeasureScript => PathOf("Extras/ros-measure.ps1");
    public static string CpuScript => PathOf("Extras/ros-cpu.ps1");

    public static string PathOf(string rel) => Path.Combine(Dir, rel.Replace('/', '\\'));

    public static Task<bool> EnsureAsync()
    {
        lock (_lock) return _ready ??= Task.Run(Extract);
    }

    private static bool Extract()
    {
        var sw = Stopwatch.StartNew();
        try
        {
            using var res = Assembly.GetExecutingAssembly().GetManifestResourceStream("pack.zip")
                ?? throw new InvalidOperationException("pack.zip is missing from this build");
            using var zip = new ZipArchive(res, ZipArchiveMode.Read);
            var root = Path.GetFullPath(Dir) + Path.DirectorySeparatorChar;
            int written = 0;
            foreach (var e in zip.Entries)
            {
                if (e.FullName.EndsWith('/')) continue;
                var target = Path.GetFullPath(Path.Combine(root, e.FullName.Replace('/', '\\')));
                if (!target.StartsWith(root, StringComparison.OrdinalIgnoreCase)) continue;
                var bytes = new byte[e.Length];
                using (var s = e.Open()) s.ReadExactly(bytes);
                if (Same(target, bytes)) continue;
                Directory.CreateDirectory(Path.GetDirectoryName(target)!);
                var tmp = target + ".new";
                File.WriteAllBytes(tmp, bytes);
                File.Move(tmp, target, overwrite: true);
                written++;
            }
            var old = Path.Combine(SecureDir.Root, "Extras");
            if (Directory.Exists(old)) try { Directory.Delete(old, true); } catch { }
            LogService.Info(written == 0
                ? $"Scripts checked in {sw.ElapsedMilliseconds} ms ({PackCatalog.FileCount} files, pack {Hash[..8]})"
                : $"Scripts unpacked to {Dir}: {written} of {PackCatalog.FileCount} files written in {sw.ElapsedMilliseconds} ms (pack {Hash[..8]})");
            return true;
        }
        catch (Exception ex)
        {
            LogService.Error("Could not unpack the scripts: " + ex.Message);
            lock (_lock) _ready = null;
            return false;
        }
    }

    private static bool Same(string path, byte[] bytes)
    {
        try
        {
            var fi = new FileInfo(path);
            if (!fi.Exists || fi.Length != bytes.Length) return false;
            return File.ReadAllBytes(path).AsSpan().SequenceEqual(bytes);
        }
        catch { return false; }
    }
}
