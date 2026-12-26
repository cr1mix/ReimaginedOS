// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Finds installed games from what the launchers write on this PC. Reads files and the registry, changes nothing, goes nowhere online.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Win32;

namespace ReimaginedOS.ToolBox.Services;

/// <summary>Target is a launcher address (steam://...) or a program; Arguments only go with a program.</summary>
public sealed record Game(string Id, string Name, string Store, string Folder, string Target, string Arguments = "", string? Cover = null, string? IconFile = null);

public static partial class GameLibrary
{
    public static List<Game> Find()
    {
        var all = new List<Game>();
        foreach (var (store, find) in new (string, Func<IEnumerable<Game>>)[] { ("Steam", Steam), ("Epic", Epic), ("GOG", Gog), ("Riot", Riot), ("Ubisoft", Ubisoft), ("Roblox", Roblox), ("Added", Added) })
        {
            try { all.AddRange(find()); }
            catch (Exception ex) { LogService.Warn($"Games: {store} could not be read: {ex.Message}"); }
        }
        return all.Where(g => g.Name.Length > 0).GroupBy(g => g.Id, StringComparer.OrdinalIgnoreCase).Select(g => g.First())
                  .OrderBy(g => g.Name, StringComparer.CurrentCultureIgnoreCase).ToList();
    }

    [GeneratedRegex("\"(\\w+)\"\\s+\"((?:[^\"\\\\]|\\\\.)*)\"")]
    private static partial Regex VdfRx();

    private static List<(string Key, string Value)> Vdf(string file) =>
        VdfRx().Matches(File.ReadAllText(file)).Select(m => (m.Groups[1].Value, m.Groups[2].Value.Replace(@"\\", @"\"))).ToList();

    private static IEnumerable<Game> Steam()
    {
        using var k = Registry.CurrentUser.OpenSubKey(@"Software\Valve\Steam");
        using var m = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\Valve\Steam");
        var root = (k?.GetValue("SteamPath") as string ?? m?.GetValue("InstallPath") as string ?? "").Replace('/', '\\');
        if (!Directory.Exists(root)) yield break;
        var libs = new List<string> { root };
        var vdf = Path.Combine(root, "steamapps", "libraryfolders.vdf");
        if (File.Exists(vdf)) libs.AddRange(Vdf(vdf).Where(x => x.Key == "path").Select(x => x.Value));
        foreach (var lib in libs.Select(Path.TrimEndingDirectorySeparator).Distinct(StringComparer.OrdinalIgnoreCase))
        {
            var apps = Path.Combine(lib, "steamapps");
            if (!Directory.Exists(apps)) continue;
            foreach (var acf in Directory.EnumerateFiles(apps, "appmanifest_*.acf"))
            {
                List<(string Key, string Value)> v;
                try { v = Vdf(acf); } catch { continue; }
                string get(string key) => v.FirstOrDefault(x => x.Key.Equals(key, StringComparison.OrdinalIgnoreCase)).Value ?? "";
                var (id, name, dir) = (get("appid"), get("name"), Path.Combine(apps, "common", get("installdir")));
                if (id.Length == 0 || !id.All(char.IsDigit) || id == "228980" || get("installdir").Length == 0 || !Directory.Exists(dir)) continue;
                if (Regex.IsMatch(name, @"^(Proton |Steam Linux Runtime|SteamVR$|Steamworks)")) continue;
                yield return new Game("steam:" + id, name, "Steam", dir, "steam://rungameid/" + id, Cover: SteamCover(root, id), IconFile: MainExe(dir));
            }
        }
    }

    private static string? SteamCover(string root, string id)
    {
        var cache = Path.Combine(root, "appcache", "librarycache");
        var old = Path.Combine(cache, id + "_library_600x900.jpg");
        if (File.Exists(old)) return old;
        var dir = Path.Combine(cache, id);
        try { return Directory.Exists(dir) ? Directory.EnumerateFiles(dir, "library_600x900.jpg", SearchOption.AllDirectories).FirstOrDefault() : null; }
        catch { return null; }
    }

    private static IEnumerable<Game> Epic()
    {
        var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Epic", "EpicGamesLauncher", "Data", "Manifests");
        if (!Directory.Exists(dir)) yield break;
        foreach (var f in Directory.EnumerateFiles(dir, "*.item"))
        {
            JsonElement e;
            try { using var d = JsonDocument.Parse(File.ReadAllText(f)); e = d.RootElement.Clone(); } catch { continue; }
            var (app, folder, exe) = (e.Str("AppName"), e.Str("InstallLocation"), e.Str("LaunchExecutable"));
            if (app.Length == 0 || exe.Length == 0 || !Directory.Exists(folder)) continue;
            if (e.TryGetProperty("AppCategories", out var c) && c.ValueKind == JsonValueKind.Array && !c.EnumerateArray().Any(x => x.GetString() == "games")) continue;
            var (ns, item) = (e.Str("CatalogNamespace"), e.Str("CatalogItemId"));
            var id = ns.Length > 0 && item.Length > 0 ? $"{ns}%3A{item}%3A{app}" : app;
            if (!Regex.IsMatch(id, @"^[\w%.\-]+$")) continue;
            yield return new Game("epic:" + app, e.Str("DisplayName"), "Epic", folder, $"com.epicgames.launcher://apps/{id}?action=launch&silent=true", IconFile: Path.Combine(folder, exe.Replace('/', '\\')));
        }
    }

    private static IEnumerable<Game> Gog()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\GOG.com\Games");
        foreach (var n in k?.GetSubKeyNames() ?? Array.Empty<string>())
        {
            using var g = k!.OpenSubKey(n);
            var (name, path, exe) = (g?.GetValue("gameName") as string ?? "", g?.GetValue("path") as string ?? "", g?.GetValue("exe") as string ?? "");
            if ((g?.GetValue("dependsOn") as string ?? "").Length > 0 || !File.Exists(exe) || !Directory.Exists(path)) continue;
            yield return new Game("gog:" + n, name, "GOG", path, exe, IconFile: exe);
        }
    }

    private static IEnumerable<Game> Riot()
    {
        var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Riot Games");
        var installs = Path.Combine(root, "RiotClientInstalls.json");
        if (!File.Exists(installs)) yield break;
        string client;
        using (var d = JsonDocument.Parse(File.ReadAllText(installs))) client = d.RootElement.Str("rc_default").Replace('/', '\\');
        var meta = Path.Combine(root, "Metadata");
        if (!File.Exists(client) || !Directory.Exists(meta)) yield break;
        foreach (var (product, name) in new[] { ("valorant", "VALORANT"), ("league_of_legends", "League of Legends"), ("bacon", "Legends of Runeterra") })
        {
            var yaml = Path.Combine(meta, product + ".live", product + ".live.product_settings.yaml");
            if (!File.Exists(yaml)) continue;
            var m = Regex.Match(File.ReadAllText(yaml), "product_install_full_path:\\s*\"?([^\"\\r\\n]+)");
            var folder = m.Groups[1].Value.Trim().Replace('/', '\\');
            if (!m.Success || !Directory.Exists(folder)) continue;
            yield return new Game("riot:" + product, name, "Riot", folder, client, $"--launch-product={product} --launch-patchline=live", IconFile: MainExe(folder));
        }
    }

    private static IEnumerable<Game> Ubisoft()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs");
        foreach (var n in k?.GetSubKeyNames() ?? Array.Empty<string>())
        {
            using var g = k!.OpenSubKey(n);
            var dir = Path.TrimEndingDirectorySeparator((g?.GetValue("InstallDir") as string ?? "").Replace('/', '\\'));
            if (!n.All(char.IsDigit) || !Directory.Exists(dir)) continue;
            yield return new Game("ubisoft:" + n, Path.GetFileName(dir), "Ubisoft", dir, $"uplay://launch/{n}/0", IconFile: MainExe(dir));
        }
    }

    private static IEnumerable<Game> Roblox()
    {
        // the address handler always names the current version, old version folders stay on the disk
        using var k = Registry.CurrentUser.OpenSubKey(@"Software\Classes\roblox-player\shell\open\command");
        var m = Regex.Match(k?.GetValue("") as string ?? "", "^\"([^\"]+RobloxPlayerBeta[.]exe)\"", RegexOptions.IgnoreCase);
        if (m.Success && File.Exists(m.Groups[1].Value)) yield return new Game("roblox", "Roblox", "Roblox", Path.GetDirectoryName(m.Groups[1].Value)!, m.Groups[1].Value, IconFile: m.Groups[1].Value);
    }

    private static IEnumerable<Game> Added() => GameStore.Current.Added.Where(a => File.Exists(a.Exe))
        .Select(a => new Game("added:" + a.Exe, a.Name, "Added by you", Path.GetDirectoryName(a.Exe)!, a.Exe, IconFile: a.Exe));

    // ---- the programs of a game, by file name. A session looks for these names in the process list.

    [GeneratedRegex(@"crash|redist|setup|unins|install|dxweb|dotnet|easyanticheat|battleye|beservice|eaanticheat|cleanup|report|updater|helper|benchmark|cefprocess|subprocess|touchup|prereq", RegexOptions.IgnoreCase)]
    private static partial Regex HelperRx();

    private static List<FileInfo> Programs(string folder)
    {
        var opt = new EnumerationOptions { RecurseSubdirectories = true, MaxRecursionDepth = 6, IgnoreInaccessible = true, AttributesToSkip = FileAttributes.ReparsePoint };
        try { return new DirectoryInfo(folder).EnumerateFiles("*.exe", opt).Where(f => !HelperRx().IsMatch(f.Name)).Take(300).ToList(); }
        catch { return new(); }
    }

    private static string? MainExe(string folder) => Programs(folder).OrderByDescending(f => f.Length).FirstOrDefault()?.FullName;

    public static HashSet<string> ProcessNames(Game g)
    {
        if (g.Id.StartsWith("added:")) return new(StringComparer.OrdinalIgnoreCase) { Path.GetFileName(g.Target) };
        var names = Programs(g.Folder).Select(f => f.Name).ToHashSet(StringComparer.OrdinalIgnoreCase);
        // A launcher can stay open after the game: it only counts when there is nothing else
        var games = names.Where(n => !n.Contains("launcher", StringComparison.OrdinalIgnoreCase)).ToHashSet(StringComparer.OrdinalIgnoreCase);
        return games.Count > 0 ? games : names;
    }
}
