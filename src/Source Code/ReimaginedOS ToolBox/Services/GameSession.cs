// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// A game session: background apps the user picked are slowed down or closed while a game runs, and put back afterwards.
// The game and its anticheat are only looked up by name in the process list. They are never opened, changed or read.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace ReimaginedOS.ToolBox.Services;

public sealed record BackgroundApp(string Exe, string Name, ulong Memory, int Count);

public static class GameSession
{
    public enum Phase { Idle, Starting, Playing }

    public static Phase State { get; private set; }
    public static Game? Current { get; private set; }
    public static DateTime Started { get; private set; }
    /// <summary>Counted without the clock: Windows may correct the clock while you play.</summary>
    public static TimeSpan Played => System.Diagnostics.Stopwatch.GetElapsedTime(_startedAt);
    private static long _startedAt;
    public static int SlowedApps { get { lock (_lock) return _slowed.Values.Select(s => s.Name).Distinct(StringComparer.OrdinalIgnoreCase).Count(); } }
    public static int? Fps => _fps?.Now;
    public static int ClosedApps { get { lock (_lock) return _closed.Count; } }
    public static event Action? Changed;

    private sealed class Slowed { public int Pid { get; set; } public string Name { get; set; } = ""; public long Created { get; set; } public uint Priority { get; set; } }
    private sealed class Journal { public List<Slowed> Slowed { get; set; } = new(); public List<string> Closed { get; set; } = new(); }

    private static readonly object _lock = new();
    private static readonly Dictionary<int, Slowed> _slowed = new();
    private static readonly List<string> _closed = new();
    private static FpsCounter? _fps;
    private static CancellationTokenSource? _stop;
    private static Task _run = Task.CompletedTask;
    private static string JournalPath => Path.Combine(AppSettings.Folder, "session.json");

    // ---- what may never be touched: Windows itself, anticheats, game launchers and the ToolBox

    private static readonly HashSet<string> Off = new(StringComparer.OrdinalIgnoreCase)
    {
        "System", "Registry", "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe", "svchost.exe", "dwm.exe", "explorer.exe", "audiodg.exe",
        "fontdrvhost.exe", "sihost.exe", "taskhostw.exe", "ctfmon.exe", "conhost.exe", "dllhost.exe", "RuntimeBroker.exe", "StartMenuExperienceHost.exe", "SearchHost.exe",
        "ShellExperienceHost.exe", "ShellHost.exe", "TextInputHost.exe", "ApplicationFrameHost.exe", "SystemSettings.exe", "SecurityHealthSystray.exe", "MsMpEng.exe", "NisSrv.exe", "consent.exe",
        "LogonUI.exe", "LockApp.exe", "backgroundTaskHost.exe", "smartscreen.exe", "taskmgr.exe", "reimaginedos_toolbox.exe",
        "steam.exe", "steamwebhelper.exe", "steamservice.exe", "GameOverlayUI.exe", "EpicGamesLauncher.exe", "EpicWebHelper.exe", "GalaxyClient.exe", "upc.exe", "UbisoftConnect.exe", "UplayWebCore.exe",
        "Battle.net.exe", "Agent.exe", "EADesktop.exe", "EABackgroundService.exe", "vgc.exe", "vgtray.exe", "vgm.exe", "BEService.exe",
    };
    private static readonly string[] OffPrefix = { "EasyAntiCheat", "EAAntiCheat", "BattlEye", "FACEIT", "Riot", "Xbox", "GameBar", "NVDisplay", "nvcontainer", "RadeonSoftware", "AMDRS" };

    private static bool MayTouch(string exe, HashSet<string>? game) =>
        !Off.Contains(exe) && !OffPrefix.Any(p => exe.StartsWith(p, StringComparison.OrdinalIgnoreCase)) && game?.Contains(exe) != true;

    private static int MySession => Process.GetCurrentProcess().SessionId;

    /// <summary>Apps the user could slow down or close, biggest first.</summary>
    public static List<BackgroundApp> RunningApps()
    {
        int session = MySession;
        var windows = Environment.GetFolderPath(Environment.SpecialFolder.Windows) + "\\";
        var games = GameLibrary.Find().Select(g => Path.TrimEndingDirectorySeparator(g.Folder) + "\\").ToList();
        var list = new List<BackgroundApp>();
        foreach (var g in LiveStats.Processes().Where(p => p.Session == session && MayTouch(p.Name, null)).GroupBy(p => p.Name, StringComparer.OrdinalIgnoreCase))
        {
            var path = PathOf(g.First().Pid);
            if (path == null || path.StartsWith(windows, StringComparison.OrdinalIgnoreCase) || games.Any(x => path.StartsWith(x, StringComparison.OrdinalIgnoreCase))) continue;
            string name = "";
            try { name = FileVersionInfo.GetVersionInfo(path).FileDescription?.Trim() ?? ""; } catch { }
            list.Add(new BackgroundApp(g.Key, name.Length is > 0 and < 60 ? name : Path.GetFileNameWithoutExtension(g.Key), (ulong)g.Sum(p => (long)p.Memory), g.Count()));
        }
        return list.OrderByDescending(a => a.Memory).ToList();
    }

    // ---- the session

    public static bool Start(Game g)
    {
        lock (_lock)
        {
            if (State != Phase.Idle) return false;
            State = Phase.Starting;
            Current = g;
            Started = DateTime.Now; _startedAt = System.Diagnostics.Stopwatch.GetTimestamp();
            _stop = new CancellationTokenSource();
        }
        _run = Task.Run(() => RunAsync(g, _stop.Token));
        Raise();
        return true;
    }

    /// <summary>Puts the background apps back now. The game keeps running.</summary>
    public static async Task EndAsync()
    {
        _stop?.Cancel();
        try { await _run; } catch { }
    }

    private static async Task RunAsync(Game g, CancellationToken stop)
    {
        bool sim = AppSettings.Current.SimulationMode;
        var samples = new List<LiveSample>();
        LiveStats.Start(ping: true);
        try
        {
            var names = GameLibrary.ProcessNames(g);
            LogService.Info($"{(sim ? "[SIM] " : "")}Game session: {g.Name}");
            if (!sim)
            {
                CloseChosen(names);
                SlowChosen(names);
                if (!IsRunning(names) && !UserLaunch.Open(g.Target, g.Arguments)) { Notice(g.Name, "The game could not be started. The Log page has the reason.", false); return; }
            }
            // A launcher may update the game or ask for a sign-in first
            var limit = Environment.TickCount64 + (sim ? 3_000 : 600_000);
            while (!sim && !IsRunning(names))
            {
                if (Environment.TickCount64 > limit) { Notice(g.Name, "The game did not start within 10 minutes, so the background apps are back to normal.", false); return; }
                await Task.Delay(2000, stop);
            }
            Started = DateTime.Now; _startedAt = System.Diagnostics.Stopwatch.GetTimestamp();
            State = Phase.Playing;
            Raise();
            if (!sim) { _fps = FpsCounter.TryStart(); _fps?.Watch(Pids(names)); }
            int gone = 0;
            for (int round = 1; gone < 4; round++)
            {
                await Task.Delay(3000, stop);
                if (LiveStats.Last is { } s) samples.Add(s);
                gone = sim || IsRunning(names) ? 0 : gone + 1;
                if (gone == 0) _fps?.Watch(Pids(names));
                if (!sim && round % 5 == 0) SlowChosen(names);   // browsers start new processes all the time
            }
        }
        catch (OperationCanceledException) { }
        catch (Exception ex) { LogService.Error("Game session: " + ex.Message); }
        finally
        {
            LiveStats.Stop(ping: true);
            var fps = _fps?.Result();
            _fps?.Close();
            _fps = null;
            int slowed = SlowedApps, closed = ClosedApps;
            if (!sim) Restore();
            if (State == Phase.Playing) Finish(g, samples, fps, slowed, closed, sim);
            lock (_lock) { State = Phase.Idle; Current = null; }
            Raise();
        }
    }

    private static void Finish(Game g, List<LiveSample> samples, FpsResult? fps, int slowed, int closed, bool sim)
    {
        var length = Played;
        if (sim || length.TotalSeconds < 60) return;
        static int? avg(IEnumerable<double> v) { var l = v.ToList(); return l.Count == 0 ? null : (int)Math.Round(l.Average()); }
        static int? max(IEnumerable<int> v) { var l = v.ToList(); return l.Count == 0 ? null : l.Max(); }
        var pings = samples.Where(s => s.PingMs != null).Select(s => s.PingMs!.Value).ToList();
        GameStore.Current.AddSession(new PlayedSession
        {
            GameId = g.Id, Game = g.Name, Started = Started, Seconds = (int)length.TotalSeconds, Slowed = slowed, Closed = closed,
            CpuAvg = avg(samples.Where(s => s.Cpu != null).Select(s => s.Cpu!.Value * 100)), GpuAvg = avg(samples.Where(s => s.Gpu != null).Select(s => s.Gpu!.Value * 100)),
            GpuTempMax = max(samples.Where(s => s.GpuTempC != null).Select(s => s.GpuTempC!.Value)), MemoryMax = max(samples.Select(s => (int)Math.Round(s.Memory * 100))),
            Fps = fps?.Average, FpsLow = fps?.Low, FpsGraph = fps?.Graph,
            PingAvg = avg(pings.Select(p => (double)p)), PingMax = max(pings),
        });
        LogService.Success($"Game session: {g.Name} ended after {Duration(length)}, background apps are back to normal");
        Notice(g.Name, $"You played {Duration(length)}{(fps == null ? "" : $" at {fps.Average} FPS on average, 1% low {fps.Low}")}. The Games page has the session.", true);
    }

    public static string Duration(TimeSpan t) => t.TotalHours >= 1 ? $"{(int)t.TotalHours} h {t.Minutes} min" : $"{Math.Max(1, (int)t.TotalMinutes)} min";

    /// <summary>With a visible window: Roblox and others keep a hidden process in the tray after you close them.</summary>
    private static bool IsRunning(HashSet<string> names)
    {
        var pids = Pids(names);
        if (pids.Count == 0) return false;
        return AppWindows(pids).Count > 0;
    }

    private static HashSet<int> Pids(HashSet<string> names) => LiveStats.Processes().Where(p => names.Contains(p.Name)).Select(p => p.Pid).ToHashSet();

    private static void Raise() { var q = App.UiQueue; if (q == null || q.HasThreadAccess) Changed?.Invoke(); else q.TryEnqueue(() => Changed?.Invoke()); }

    private static void Notice(string title, string text, bool good) => App.UiQueue?.TryEnqueue(() =>
        App.Window?.ShowNotice(title, text, good ? Microsoft.UI.Xaml.Controls.InfoBarSeverity.Success : Microsoft.UI.Xaml.Controls.InfoBarSeverity.Warning));

    // ---- background apps

    [StructLayout(LayoutKind.Sequential)] private struct Throttling { public uint Version, ControlMask, StateMask; }
    [DllImport("kernel32.dll")] private static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr h);
    [DllImport("kernel32.dll")] private static extern bool SetProcessInformation(IntPtr h, int cls, ref Throttling info, int size);
    [DllImport("kernel32.dll")] private static extern uint GetPriorityClass(IntPtr h);
    [DllImport("kernel32.dll")] private static extern bool SetPriorityClass(IntPtr h, uint cls);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern bool QueryFullProcessImageNameW(IntPtr h, uint flags, System.Text.StringBuilder path, ref int size);
    private const uint QueryLimited = 0x1000, SetInformation = 0x0200, IdlePriority = 0x40;

    private static string? PathOf(int pid)
    {
        var h = OpenProcess(QueryLimited, false, pid);
        if (h == IntPtr.Zero) return null;
        try { var sb = new System.Text.StringBuilder(1024); int n = sb.Capacity; return QueryFullProcessImageNameW(h, 0, sb, ref n) ? sb.ToString() : null; }
        finally { CloseHandle(h); }
    }

    /// <summary>The same thing as Efficiency mode in Task Manager: low priority, and slow cores or clocks where the processor has them.</summary>
    private static bool Efficiency(int pid, bool on, uint priority, out uint before)
    {
        before = 0;
        var h = OpenProcess(QueryLimited | SetInformation, false, pid);
        if (h == IntPtr.Zero) return false;
        try
        {
            before = GetPriorityClass(h);
            var t = new Throttling { Version = 1, ControlMask = on ? 1u : 0u, StateMask = on ? 1u : 0u };
            SetProcessInformation(h, 4, ref t, Marshal.SizeOf<Throttling>());
            return before != 0 && SetPriorityClass(h, priority);
        }
        finally { CloseHandle(h); }
    }

    private static void SlowChosen(HashSet<string> game)
    {
        int session = MySession;
        bool added = false;
        foreach (var p in LiveStats.Processes().Where(p => p.Session == session && MayTouch(p.Name, game) && GameStore.Current.RuleFor(p.Name) == AppRule.Slow))
        {
            lock (_lock) if (_slowed.TryGetValue(p.Pid, out var s) && s.Created == p.Created) continue;
            if (!Efficiency(p.Pid, true, IdlePriority, out var before)) continue;
            lock (_lock) _slowed[p.Pid] = new Slowed { Pid = p.Pid, Name = p.Name, Created = p.Created, Priority = before };
            added = true;
        }
        if (added) { WriteJournal(); Raise(); }
    }

    private delegate bool WindowProc(IntPtr w, IntPtr l);
    [DllImport("user32.dll")] private static extern bool EnumWindows(WindowProc cb, IntPtr l);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr w);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
    [DllImport("user32.dll")] private static extern IntPtr GetWindow(IntPtr w, uint cmd);
    [DllImport("user32.dll")] private static extern int GetWindowLongW(IntPtr w, int index);
    [DllImport("user32.dll")] private static extern bool PostMessageW(IntPtr w, uint msg, IntPtr a, IntPtr b);

    /// <summary>The windows a person sees in the taskbar. Helper windows count as visible for Windows too; an app that loses one can hang.</summary>
    private static List<IntPtr> AppWindows(HashSet<int> pids)
    {
        const int toolWindow = 0x80, noActivate = 0x08000000;
        var list = new List<IntPtr>();
        EnumWindows((w, _) =>
        {
            if (IsWindowVisible(w) && GetWindowThreadProcessId(w, out var pid) != 0 && pids.Contains(pid) && GetWindow(w, 4) == IntPtr.Zero && (GetWindowLongW(w, -20) & (toolWindow | noActivate)) == 0) list.Add(w);
            return true;
        }, IntPtr.Zero);
        return list;
    }

    /// <summary>Asks the apps to close, like the X button. Nothing is ended by force, so unsaved work can still ask.</summary>
    private static void CloseChosen(HashSet<string> game)
    {
        int session = MySession;
        var targets = LiveStats.Processes().Where(p => p.Session == session && MayTouch(p.Name, game) && GameStore.Current.RuleFor(p.Name) == AppRule.Close).ToList();
        if (targets.Count == 0) return;
        var paths = targets.GroupBy(p => p.Name, StringComparer.OrdinalIgnoreCase).ToDictionary(g => g.Key, g => PathOf(g.First().Pid), StringComparer.OrdinalIgnoreCase);
        var pids = targets.Select(p => p.Pid).ToHashSet();
        foreach (var w in AppWindows(pids)) PostMessageW(w, 0x0010, IntPtr.Zero, IntPtr.Zero);
        var until = Environment.TickCount64 + 6_000;
        List<string> open;
        do
        {
            Thread.Sleep(500);
            open = LiveStats.Processes().Where(p => p.Session == session).Select(p => p.Name).ToList();
        } while (Environment.TickCount64 < until && paths.Keys.Any(n => open.Contains(n, StringComparer.OrdinalIgnoreCase)));
        foreach (var (name, path) in paths)
        {
            if (open.Contains(name, StringComparer.OrdinalIgnoreCase)) { LogService.Info($"{name} stayed open (it may be asking something, or it lives in the tray)"); continue; }
            if (path != null) lock (_lock) _closed.Add(path);
        }
        WriteJournal();
        Raise();
    }

    private static void WriteJournal()
    {
        try
        {
            Journal j;
            lock (_lock) j = new Journal { Slowed = _slowed.Values.ToList(), Closed = _closed.ToList() };
            Directory.CreateDirectory(AppSettings.Folder);
            File.WriteAllText(JournalPath, JsonSerializer.Serialize(j));
        }
        catch (Exception ex) { LogService.Warn("Game session: " + ex.Message); }
    }

    private static void Restore()
    {
        List<Slowed> slowed; List<string> closed;
        lock (_lock) { slowed = _slowed.Values.ToList(); closed = _closed.ToList(); _slowed.Clear(); _closed.Clear(); }
        var now = LiveStats.Processes().ToDictionary(p => p.Pid);
        foreach (var s in slowed)
            if (now.TryGetValue(s.Pid, out var p) && p.Created == s.Created && MayTouch(p.Name, null)) Efficiency(s.Pid, false, s.Priority == 0 ? 0x20 : s.Priority, out _);
        foreach (var path in closed.Where(File.Exists)) UserLaunch.Open(path);
        try { File.Delete(JournalPath); } catch { }
    }

    /// <summary>After a crash or a power cut during a session: puts back what the last session changed.</summary>
    public static void RecoverAfterCrash()
    {
        if (AppSettings.Current.SimulationMode) return;
        FpsCounter.StopLeftover();
        if (!File.Exists(JournalPath)) return;
        try
        {
            var j = JsonSerializer.Deserialize<Journal>(File.ReadAllText(JournalPath)) ?? new();
            lock (_lock) foreach (var s in j.Slowed) _slowed[s.Pid] = s;
            LogService.Info("The last game session did not end normally. Background apps are set back.");
        }
        catch (Exception ex) { LogService.Warn("Game session: " + ex.Message); }
        Restore();
    }
}
