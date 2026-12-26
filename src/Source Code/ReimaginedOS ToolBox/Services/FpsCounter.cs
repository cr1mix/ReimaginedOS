// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Frames per second of the game that is being played, the way PresentMon counts them: Windows itself reports every frame a
// program hands over (event tracing). Nothing is loaded into the game, drawn over it, or opened. Needs administrator rights.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;

namespace ReimaginedOS.ToolBox.Services;

/// <summary>Average, and the "1% low": the average of the slowest 1% of the frames.</summary>
public sealed record FpsResult(int Average, int Low, List<int> Graph);

public sealed unsafe class FpsCounter
{
    private const string SessionName = "ReimaginedOS ToolBox FPS";
    private const double BinMs = 0.05, LongestMs = 1000;   // a gap of a second or more is a loading screen, not a frame

    private static readonly Guid Dxgi = new("ca11c036-0102-4a2d-a6ad-f03cfed5d3c9");      // DirectX 10 to 12
    private static readonly Guid D3D9 = new("783aca0a-790e-4d7f-8451-aa850511c6b9");
    private static readonly Guid Kernel = new("802ec45a-1e99-4b83-9920-87c98277ba9d");    // everything, also Vulkan and OpenGL

    // one instance at a time; the callback from Windows is static
    private static FpsCounter? _live;

    private sealed class Stream { public long Last; public readonly List<float> Pending = new(); }
    private readonly Dictionary<(int Pid, bool Kernel, long Chain), Stream> _streams = new();
    private readonly object _lock = new();
    private volatile HashSet<int> _pids = new();

    private readonly int[] _bins = new int[(int)(LongestMs / BinMs) + 1];
    private long _frames;
    private double _seconds;
    private readonly List<int> _perSecond = new();
    private ulong _session, _trace;
    private Timer? _timer;
    private Thread? _reader;

    /// <summary>Frames in the last second, null while the game is in the background or draws nothing.</summary>
    public int? Now { get; private set; }

    public void Watch(HashSet<int> pids) => _pids = pids;

    public static FpsCounter? TryStart()
    {
        if (!Elevation.IsAdmin) return null;
        var c = new FpsCounter();
        if (Interlocked.CompareExchange(ref _live, c, null) != null) return null;
        if (c.Open()) return c;
        c.Close();
        return null;
    }

    private bool Open()
    {
        StopLeftover();
        var p = Properties();
        try
        {
            uint rc = StartTraceW(out _session, SessionName, p);
            if (rc != 0) { LogService.Info($"The FPS counter is not available (Windows says {rc})"); _session = 0; return false; }
        }
        finally { Marshal.FreeHGlobal(p); }

        // only the "frame handed over" events, so this costs next to nothing
        bool any = Enable(Dxgi, 0x2, 42, 55) | Enable(D3D9, 0x2, 1) | Enable(Kernel, 0x8000000, 184);
        if (!any) { LogService.Info("The FPS counter is not available on this Windows"); return false; }

        const int logfile = 448;
        var f = (byte*)NativeMemory.AllocZeroed(logfile);
        var name = Marshal.StringToHGlobalUni(SessionName);
        try
        {
            *(IntPtr*)(f + 8) = name;
            *(uint*)(f + 28) = 0x100 | 0x10000000;   // real time, event records
            *(delegate* unmanaged<byte*, void>*)(f + 424) = &OnEvent;
            _trace = OpenTraceW(f);
        }
        finally { NativeMemory.Free(f); Marshal.FreeHGlobal(name); }
        if (_trace == ulong.MaxValue) { _trace = 0; LogService.Info("The FPS counter could not read the events"); return false; }

        ulong handle = _trace;
        _reader = new Thread(() => { ulong h = handle; ProcessTrace(&h, 1, null, null); }) { IsBackground = true, Name = "FPS" };
        _reader.Start();
        _timer = new Timer(_ => EverySecond(), null, 1000, 1000);
        return true;
    }

    private bool Enable(Guid provider, ulong keyword, params ushort[] ids)
    {
        // EVENT_FILTER_EVENT_ID: keep these events, drop the rest
        byte* ev = stackalloc byte[4 + ids.Length * 2];
        ev[0] = 1; ev[1] = 0;
        *(ushort*)(ev + 2) = (ushort)ids.Length;
        for (int i = 0; i < ids.Length; i++) *(ushort*)(ev + 4 + i * 2) = ids[i];
        byte* filter = stackalloc byte[16];
        *(ulong*)filter = (ulong)ev;
        *(uint*)(filter + 8) = (uint)(4 + ids.Length * 2);
        *(uint*)(filter + 12) = 0x80000200;
        byte* par = stackalloc byte[48];
        new Span<byte>(par, 48).Clear();
        *(uint*)par = 2;
        *(byte**)(par + 32) = filter;
        *(uint*)(par + 40) = 1;
        return EnableTraceEx2(_session, &provider, 1, 5, keyword, 0, 0, par) == 0;
    }

    [UnmanagedCallersOnly]
    private static void OnEvent(byte* e)
    {
        // must never throw: Windows calls it
        try { _live?.Add(e); } catch { }
    }

    private void Add(byte* e)
    {
        int pid = *(int*)(e + 12);
        if (!_pids.Contains(pid)) return;
        long at = *(long*)(e + 16);
        ref Guid provider = ref *(Guid*)(e + 24);
        ushort id = *(ushort*)(e + 40);
        ushort length = *(ushort*)(e + 86);
        byte* data = *(byte**)(e + 96);
        bool kernel = provider == Kernel;
        if (kernel ? id != 184 : provider == D3D9 ? id != 1 : provider != Dxgi || id is not (42 or 55)) return;
        long chain = 0;
        if (!kernel && length >= 12)
        {
            if ((*(uint*)(data + 8) & 1) != 0) return;   // DXGI_PRESENT_TEST: only asks whether the window is visible
            chain = *(long*)data;
        }
        lock (_lock)
        {
            var key = (pid, kernel, chain);
            if (!_streams.TryGetValue(key, out var s)) { if (_streams.Count > 64) return; _streams[key] = s = new Stream(); }
            if (s.Last != 0 && at > s.Last)
            {
                double ms = (at - s.Last) / 10000.0;
                if (ms < LongestMs && s.Pending.Count < 20000) s.Pending.Add((float)ms);
            }
            s.Last = at;
        }
    }

    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);

    private void EverySecond()
    {
        // in the background games slow down on purpose; that says nothing about the PC
        GetWindowThreadProcessId(GetForegroundWindow(), out int front);
        bool playing = _pids.Contains(front);
        lock (_lock)
        {
            // one frame can show up twice (DirectX and the kernel), and a game can have a second swap chain for its overlay
            var best = _streams.Where(s => !s.Key.Kernel).OrderByDescending(s => s.Value.Pending.Count).FirstOrDefault();
            if (best.Value == null || best.Value.Pending.Count < 5) best = _streams.Where(s => s.Key.Kernel).OrderByDescending(s => s.Value.Pending.Count).FirstOrDefault();
            var frames = best.Value?.Pending;
            double seconds = frames == null ? 0 : frames.Sum(x => (double)x) / 1000;
            if (playing && frames is { Count: >= 5 } && seconds > 0)
            {
                foreach (var ms in frames) _bins[Math.Min(_bins.Length - 1, (int)(ms / BinMs))]++;
                _frames += frames.Count;
                _seconds += seconds;
                Now = (int)Math.Round(frames.Count / seconds);
                _perSecond.Add(Now.Value);
            }
            else Now = null;
            foreach (var s in _streams.Values) s.Pending.Clear();
        }
    }

    /// <summary>Null when there was too little to say anything honest.</summary>
    public FpsResult? Result()
    {
        lock (_lock)
        {
            if (_frames < 600 || _seconds < 20) return null;
            long want = Math.Max(1, _frames / 100), left = want;
            double slow = 0;
            for (int i = _bins.Length - 1; i >= 0 && left > 0; i--)
            {
                long n = Math.Min(left, _bins[i]);
                slow += n * (i + 0.5) * BinMs;
                left -= n;
            }
            return new FpsResult((int)Math.Round(_frames / _seconds), (int)Math.Round(1000 / (slow / want)), Shrink(_perSecond, 60));
        }
    }

    private static List<int> Shrink(List<int> v, int points)
    {
        if (v.Count <= points) return v.ToList();
        var list = new List<int>(points);
        for (int i = 0; i < points; i++)
        {
            int a = (int)((long)i * v.Count / points), b = Math.Max(a + 1, (int)((long)(i + 1) * v.Count / points));
            list.Add((int)Math.Round(v.Skip(a).Take(b - a).Average()));
        }
        return list;
    }

    public void Close()
    {
        _timer?.Dispose();
        if (_session != 0) StopLeftover();
        if (_trace != 0) CloseTrace(_trace);
        _reader?.Join(3000);
        _session = _trace = 0;
        Interlocked.CompareExchange(ref _live, null, this);
    }

    /// <summary>A trace outlives the program that started it, so a crash would leave it on until the next restart.</summary>
    public static void StopLeftover()
    {
        if (!Elevation.IsAdmin) return;
        var p = Properties();
        try { ControlTraceW(0, SessionName, p, 1); }
        finally { Marshal.FreeHGlobal(p); }
    }

    private static IntPtr Properties()
    {
        const int size = 120 + 2 * 260;   // EVENT_TRACE_PROPERTIES and room for the name
        var p = Marshal.AllocHGlobal(size);
        new Span<byte>((void*)p, size).Clear();
        Marshal.WriteInt32(p, 0, size);
        Marshal.WriteInt32(p, 40, 1);            // the precise clock
        Marshal.WriteInt32(p, 44, 0x20000);      // WNODE_FLAG_TRACED_GUID
        Marshal.WriteInt32(p, 48, 64);           // KB per buffer
        Marshal.WriteInt32(p, 64, 0x100);        // real time, no file
        Marshal.WriteInt32(p, 68, 1);            // hand the events over every second
        Marshal.WriteInt32(p, 116, 120);
        return p;
    }

    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] private static extern uint StartTraceW(out ulong session, string name, IntPtr properties);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] private static extern uint ControlTraceW(ulong session, string name, IntPtr properties, uint code);
    [DllImport("advapi32.dll")] private static extern uint EnableTraceEx2(ulong session, Guid* provider, uint code, byte level, ulong any, ulong all, uint timeout, void* parameters);
    [DllImport("advapi32.dll")] private static extern ulong OpenTraceW(void* logfile);
    [DllImport("advapi32.dll")] private static extern uint ProcessTrace(ulong* handles, uint count, void* start, void* end);
    [DllImport("advapi32.dll")] private static extern uint CloseTrace(ulong handle);
}
