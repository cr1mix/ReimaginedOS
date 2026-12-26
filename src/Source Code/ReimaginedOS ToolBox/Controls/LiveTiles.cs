// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Controls;

public static class LiveTiles
{
    public static void Cpu(MetricTile t, LiveSample s, List<LiveSample> h) =>
        t.Show(Percent(s.Cpu), s.ClockMHz is int m ? $"{m / 1000.0:0.0} GHz on average" : "", h.Select(x => x.Cpu), 1);

    public static void Gpu(MetricTile t, LiveSample s, List<LiveSample> h) =>
        t.Show(Percent(s.Gpu), string.Join(", ", new[] { s.GpuTempC is int c ? $"{c} °C" : "", s.GpuMemory is > 0 and ulong b ? HardwareInfo.Bytes(b) + " video memory" : "" }.Where(x => x.Length > 0)), h.Select(x => x.Gpu), 1);

    public static void Memory(MetricTile t, LiveSample s, List<LiveSample> h) =>
        t.Show(Percent(s.Memory), HardwareInfo.Bytes(s.MemoryUsed) + " in use", h.Select(x => (double?)x.Memory), 1);

    public static void Network(MetricTile t, LiveSample s, List<LiveSample> h) =>
        t.Show(s.DownBytes is double d ? Speed(d) : "–", s.UpBytes is double u ? "Upload " + Speed(u) : "", h.Select(x => x.DownBytes), Math.Max(125_000, h.Max(x => x.DownBytes ?? 0) * 1.1));

    public static void Ping(MetricTile t, LiveSample s, List<LiveSample> h)
    {
        var seen = h.Where(x => x.PingMs != null).Select(x => x.PingMs!.Value).ToList();
        int lost = h.Count(x => x.PingLost);
        // spikes matter more than the average: they are what a lag looks like
        t.Show(s.PingMs is int p ? $"{p} ms" : s.PingLost ? "No answer" : "–",
            seen.Count > 2 ? $"Worst {seen.Max()} ms, {lost} lost" : lost > 2 ? "The internet or the ping server does not answer" : "",
            h.Select(x => (double?)x.PingMs), Math.Max(60, seen.Count > 0 ? seen.Max() * 1.2 : 60));
    }

    public static string Percent(double? v) => v is double d ? $"{Math.Round(d * 100):0} %" : "–";

    /// <summary>In bits, like internet plans.</summary>
    public static string Speed(double bytes)
    {
        double k = bytes * 8 / 1000;
        return k < 1000 ? $"{k:0} Kbit/s" : k < 1_000_000 ? $"{k / 1000:0.0} Mbit/s" : $"{k / 1_000_000:0.00} Gbit/s";
    }
}
