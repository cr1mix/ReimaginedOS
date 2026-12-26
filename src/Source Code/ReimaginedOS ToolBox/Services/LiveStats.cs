// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Live readings without a driver: Windows performance counters, the graphics kernel and one process list per second.
// The process list comes from a single system call, so no other program (a game least of all) is ever opened for it.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Net.NetworkInformation;
using System.Runtime.InteropServices;
using System.Threading;
using System.Threading.Tasks;

namespace ReimaginedOS.ToolBox.Services;

public sealed record LiveSample(DateTime At, double? Cpu, int? ClockMHz, double? Gpu, int? GpuTempC, ulong? GpuMemory,
    double Memory, ulong MemoryUsed, double? DownBytes, double? UpBytes, int? PingMs, bool PingLost);

public sealed record ProcessRow(int Pid, string Name, int Session, long CpuTicks, ulong Memory, long Created);

public static class LiveStats
{
    public const int Keep = 90;
    public const string PingTarget = "1.1.1.1";

    private static readonly object _lock = new();
    private static readonly List<LiveSample> _history = new();
    private static Timer? _timer;
    private static int _users, _pingUsers, _busy;
    private static int? _ping;
    private static bool _pingLost, _pinging;

    /// <summary>Raised on a background thread.</summary>
    public static event Action<LiveSample>? Updated;

    public static LiveSample? Last { get { lock (_lock) return _history.Count == 0 ? null : _history[^1]; } }
    public static List<LiveSample> History { get { lock (_lock) return _history.ToList(); } }

    public static void Start(bool ping)
    {
        lock (_lock)
        {
            if (ping) _pingUsers++;
            // going from page to page keeps the graph; after a longer pause it starts again
            if (_users == 0 && _history.Count > 0 && DateTime.Now - _history[^1].At > TimeSpan.FromSeconds(5)) _history.Clear();
            if (++_users == 1) _timer = new Timer(_ => Tick(), null, 0, 1000);
        }
    }

    public static void Stop(bool ping)
    {
        lock (_lock)
        {
            if (ping && --_pingUsers == 0) { _ping = null; _pingLost = false; }
            if (--_users > 0) return;
            _users = 0;
            _timer?.Dispose();
            _timer = null;
        }
    }

    private static void Tick()
    {
        if (Interlocked.Exchange(ref _busy, 1) == 1) return;
        try
        {
            if (_pingUsers > 0 && !_pinging) _ = PingAsync();
            Collect();
            var mem = HardwareInfo.ReadMemoryStatus();
            var (down, up) = Network();
            var s = new LiveSample(DateTime.Now, HardwareInfo.SampleCpuLoad(), Clock(), Gpu(), GpuTemperature(), GpuMemory(),
                mem?.Load ?? 0, mem?.InUseBytes ?? 0, down, up, _pingUsers > 0 ? _ping : null, _pingUsers > 0 && _pingLost);
            lock (_lock)
            {
                if (_users == 0) return;
                _history.Add(s);
                if (_history.Count > Keep) _history.RemoveAt(0);
            }
            Updated?.Invoke(s);
        }
        catch (Exception ex) { LogOnce("Live readings: " + ex.Message); }
        finally { Volatile.Write(ref _busy, 0); }
    }

    private static readonly HashSet<string> _logged = new();
    private static void LogOnce(string m) { lock (_logged) if (!_logged.Add(m)) return; LogService.Warn(m); }

    private static async Task PingAsync()
    {
        _pinging = true;
        try
        {
            using var p = new Ping();
            var r = await p.SendPingAsync(PingTarget, 1000);
            _pingLost = r.Status != IPStatus.Success;
            _ping = _pingLost ? null : (int)r.RoundtripTime;
        }
        catch { _ping = null; _pingLost = true; }
        finally { _pinging = false; }
    }

    // ---- network: the adapter that has the gateway, so virtual adapters are not counted twice

    private static NetworkInterface? _nic;
    private static DateTime _nicAt;
    private static (long Down, long Up, DateTime At)? _net;

    private static (double?, double?) Network()
    {
        try
        {
            if (DateTime.UtcNow - _nicAt > TimeSpan.FromSeconds(30))
            {
                _nicAt = DateTime.UtcNow;
                var best = NetworkInterface.GetAllNetworkInterfaces().FirstOrDefault(n => n.OperationalStatus == OperationalStatus.Up
                    && n.NetworkInterfaceType != NetworkInterfaceType.Loopback && n.GetIPProperties().GatewayAddresses.Count > 0);
                if (best?.Id != _nic?.Id) _net = null;
                _nic = best;
            }
            if (_nic == null) return (null, null);
            var st = _nic.GetIPStatistics();
            var now = (st.BytesReceived, st.BytesSent, DateTime.UtcNow);
            var before = _net;
            _net = now;
            if (before is not { } b) return (null, null);
            var sec = (now.UtcNow - b.At).TotalSeconds;
            if (sec is < 0.2 or > 10) return (null, null);
            return (Math.Max(0, now.BytesReceived - b.Down) / sec, Math.Max(0, now.BytesSent - b.Up) / sec);
        }
        catch { _nic = null; return (null, null); }
    }

    // ---- performance counters

    [StructLayout(LayoutKind.Explicit, Size = 16)]
    private struct PdhValue { [FieldOffset(0)] public uint Status; [FieldOffset(8)] public double Value; }

    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhOpenQueryW(string? source, IntPtr user, out IntPtr query);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhAddEnglishCounterW(IntPtr query, string path, IntPtr user, out IntPtr counter);
    [DllImport("pdh.dll")] private static extern uint PdhCollectQueryData(IntPtr query);
    [DllImport("pdh.dll")] private static extern uint PdhGetFormattedCounterValue(IntPtr counter, uint format, out uint type, out PdhValue value);
    [DllImport("pdh.dll", CharSet = CharSet.Unicode)] private static extern uint PdhGetFormattedCounterArrayW(IntPtr counter, uint format, ref uint size, ref uint count, IntPtr buffer);
    private const uint FmtDoubleNoCap = 0x200 | 0x8000;

    private static IntPtr _query, _cClock, _cGpu, _cGpuMem;
    private static int _collected;

    private static void Collect()
    {
        if (_query == IntPtr.Zero)
        {
            if (PdhOpenQueryW(null, IntPtr.Zero, out _query) != 0) { _query = IntPtr.Zero; return; }
            if (PdhAddEnglishCounterW(_query, @"\Processor Information(_Total)\% Processor Performance", IntPtr.Zero, out _cClock) != 0) _cClock = IntPtr.Zero;
            if (PdhAddEnglishCounterW(_query, @"\GPU Engine(*)\Utilization Percentage", IntPtr.Zero, out _cGpu) != 0) _cGpu = IntPtr.Zero;
            if (PdhAddEnglishCounterW(_query, @"\GPU Adapter Memory(*)\Dedicated Usage", IntPtr.Zero, out _cGpuMem) != 0) _cGpuMem = IntPtr.Zero;
        }
        if (PdhCollectQueryData(_query) == 0) _collected++;
    }

    private static int _baseMHz = -1;

    private static int? Clock()
    {
        if (_cClock == IntPtr.Zero || _collected < 2) return null;
        if (_baseMHz < 0) _baseMHz = HardwareInfo.SnapshotAsync() is { IsCompletedSuccessfully: true } t ? t.Result.Cpu?.BaseMHz ?? 0 : -1;
        if (_baseMHz <= 0 || PdhGetFormattedCounterValue(_cClock, FmtDoubleNoCap, out _, out var v) != 0 || v.Status > 1 || v.Value <= 0) return null;
        return (int)(_baseMHz * v.Value / 100);
    }

    private static List<(string Name, double Value)> ReadArray(IntPtr counter)
    {
        var list = new List<(string, double)>();
        if (counter == IntPtr.Zero || _collected < 2) return list;
        uint size = 0, count = 0;
        if (PdhGetFormattedCounterArrayW(counter, FmtDoubleNoCap, ref size, ref count, IntPtr.Zero) != 0x800007D2 || size == 0) return list;
        var buf = Marshal.AllocHGlobal((int)size);
        try
        {
            if (PdhGetFormattedCounterArrayW(counter, FmtDoubleNoCap, ref size, ref count, buf) != 0) return list;
            for (int i = 0; i < count; i++)
            {
                var item = buf + i * 24;
                if ((uint)Marshal.ReadInt32(item, 8) > 1) continue;
                list.Add((Marshal.PtrToStringUni(Marshal.ReadIntPtr(item)) ?? "", BitConverter.Int64BitsToDouble(Marshal.ReadInt64(item, 16))));
            }
        }
        finally { Marshal.FreeHGlobal(buf); }
        return list;
    }

    /// <summary>Load of the busiest engine, the figure Task Manager shows. An instance is named pid_1_luid_.._phys_0_eng_0_engtype_3D.</summary>
    private static double? Gpu()
    {
        var all = ReadArray(_cGpu);
        if (all.Count == 0) return null;
        var sums = new Dictionary<string, double>();
        foreach (var (name, v) in all)
        {
            int i = name.IndexOf("luid_", StringComparison.OrdinalIgnoreCase);
            if (i >= 0) sums[name[i..]] = sums.GetValueOrDefault(name[i..]) + v;
        }
        return sums.Count == 0 ? null : Math.Clamp(sums.Values.Max() / 100, 0, 1);
    }

    private static ulong? GpuMemory()
    {
        var all = ReadArray(_cGpuMem);
        return all.Count == 0 ? null : (ulong)Math.Max(0, all.Max(x => x.Value));
    }

    // ---- graphics temperature, from the same kernel call Task Manager uses

    [StructLayout(LayoutKind.Sequential)] private struct EnumAdapters { public uint Count; public IntPtr Adapters; }
    [StructLayout(LayoutKind.Sequential)] private struct AdapterInfo { public uint Handle, LuidLow; public int LuidHigh; public uint Sources; public int Precise; }
    [StructLayout(LayoutKind.Sequential)] private struct QueryAdapter { public uint Handle; public int Type; public IntPtr Data; public uint Size; }
    [DllImport("gdi32.dll")] private static extern int D3DKMTEnumAdapters2(ref EnumAdapters e);
    [DllImport("gdi32.dll")] private static extern int D3DKMTQueryAdapterInfo(ref QueryAdapter q);

    private static uint[]? _adapters;

    private static int? GpuTemperature()
    {
        try
        {
            if (_adapters == null)
            {
                _adapters = Array.Empty<uint>();
                var e = new EnumAdapters();
                if (D3DKMTEnumAdapters2(ref e) != 0 || e.Count == 0) return null;
                int one = Marshal.SizeOf<AdapterInfo>();
                e.Adapters = Marshal.AllocHGlobal(one * (int)e.Count);
                try
                {
                    if (D3DKMTEnumAdapters2(ref e) == 0)
                        _adapters = Enumerable.Range(0, (int)e.Count).Select(i => Marshal.PtrToStructure<AdapterInfo>(e.Adapters + i * one).Handle).ToArray();
                }
                finally { Marshal.FreeHGlobal(e.Adapters); }
            }
            uint best = 0;
            const int size = 64;   // D3DKMT_ADAPTER_PERFDATA, temperature in tenths of a degree at byte 56
            var buf = Marshal.AllocHGlobal(size);
            try
            {
                foreach (var h in _adapters)
                {
                    for (int i = 0; i < size; i += 8) Marshal.WriteInt64(buf, i, 0);
                    var q = new QueryAdapter { Handle = h, Type = 62, Data = buf, Size = size };
                    if (D3DKMTQueryAdapterInfo(ref q) == 0) best = Math.Max(best, (uint)Marshal.ReadInt32(buf, 56));
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
            return best is > 0 and < 1500 ? (int)Math.Round(best / 10.0) : null;
        }
        catch { return null; }
    }

    // ---- processes

    [DllImport("ntdll.dll")] private static extern uint NtQuerySystemInformation(int cls, IntPtr buffer, int size, out int needed);

    public static List<ProcessRow> Processes()
    {
        var list = new List<ProcessRow>();
        int size = 1 << 20;
        for (int attempt = 0; attempt < 6; attempt++)
        {
            var buf = Marshal.AllocHGlobal(size);
            try
            {
                var rc = NtQuerySystemInformation(5, buf, size, out int needed);
                if (rc == 0xC0000004) { size = Math.Max(size * 2, needed + (1 << 16)); continue; }
                if (rc != 0) return list;
                for (var p = buf; ;)
                {
                    int next = Marshal.ReadInt32(p);
                    int pid = (int)Marshal.ReadInt64(p, 0x50);
                    int len = (ushort)Marshal.ReadInt16(p, 0x38);
                    var name = len > 0 ? Marshal.PtrToStringUni(Marshal.ReadIntPtr(p, 0x40), len / 2) : "";
                    if (pid != 0 && name.Length > 0)
                        list.Add(new ProcessRow(pid, name, Marshal.ReadInt32(p, 0x64), Marshal.ReadInt64(p, 0x28) + Marshal.ReadInt64(p, 0x30),
                            (ulong)Marshal.ReadInt64(p, 0x08), Marshal.ReadInt64(p, 0x20)));
                    if (next == 0) return list;
                    p += next;
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
        }
        return list;
    }
}
