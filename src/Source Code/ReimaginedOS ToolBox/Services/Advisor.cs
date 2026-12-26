// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Home: the few things worth doing on this PC right now, and what the apply changed in numbers.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Microsoft.Win32;

namespace ReimaginedOS.ToolBox.Services;

/// <summary>Target is a page tag of the ToolBox or an ms-settings address.</summary>
public sealed record Advice(string Key, string Glyph, string Title, string Text, string Button, string Target);

public sealed record Measured(int Processes, int Services, int MemoryMB);

public static class Advisor
{
    public static async Task<List<Advice>> ReadAsync()
    {
        var pc = await HardwareInfo.SnapshotAsync();
        await StatusService.WarmUpAsync();
        await Baseline.EnsureAsync();
        int reset = Baseline.Current == null ? 0 : Baseline.Changes().Count(c => c.Reset);
        var clean = CleanupService.Items().Where(c => c.Recommended).ToList();
        await CleanupService.MeasureAsync(clean);
        long junk = clean.Sum(c => c.Bytes);

        return await Task.Run(() =>
        {
            var list = new List<Advice>();
            void add(string key, string glyph, string title, string text, string button, string target) => list.Add(new(key, glyph, title, text, button, target));

            if (reset > 0) add("reset", "\uE895", reset == 1 ? "1 tweak was put back to the Windows default" : $"{reset} tweaks were put back to the Windows default",
                "A Windows update or another program did this. You can pick which ones you want again.", "See them", "changes");
            foreach (var d in Displays().Where(d => d.Best >= d.Now + 10))
                add($"hz-{d.Number}-{d.Best}", "\uE7F4", $"Display {d.Number} runs at {d.Now} Hz but can do {d.Best} Hz", "A higher refresh rate is the most visible upgrade in games. Set it under Advanced display.", "Open display settings", "ms-settings:display-advanced");
            if (pc.Gpus.FirstOrDefault(g => !g.Integrated) is { DriverDate: DateTime date } gpu && DateTime.Now - date > TimeSpan.FromDays(240))
                add($"gpu-{gpu.DriverVersion}", "\uE950", $"Your graphics driver is from {date:MMMM yyyy}", "New games often need a newer one.", "GPU section", "cat:2-GPU");
            if (TamperOff()) add("tamper", "\uE83D", "Tamper protection is off", "AME Wizard asks you to turn it off before an apply, and only you can turn it back on. It stops malware from switching Defender off.", "Open Windows Security", "windowsdefender://threatsettings");
            if (SecureBoot() == false) add("secureboot", "\uE72E", "Secure Boot is off", "Fortnite tournaments, Valorant and FACEIT can refuse to start. The Anticheat page names the BIOS setting.", "Check anticheat", "anticheat");
            if (pc.Drives.FirstOrDefault(d => d.Letter.StartsWith(Paths.SystemDrive, StringComparison.OrdinalIgnoreCase)) is { TotalBytes: > 0 } sys && (double)sys.FreeBytes / sys.TotalBytes < 0.1)
                add("space", "\uEDA2", $"Only {HardwareInfo.Bytes(sys.FreeBytes)} free on {sys.Letter}", "Windows and games slow down when the drive is nearly full.", "Clean up", "cleanup");
            else if (junk > 1L << 30) add("junk", "\uE74D", $"{HardwareInfo.Bytes(junk)} of leftovers can go", "Temporary files, old update downloads and crash reports.", "Clean up", "cleanup");
            var up = TimeSpan.FromMilliseconds(Environment.TickCount64);
            if (up.TotalDays >= 7) add("restart", "\uE777", $"Windows has been running for {(int)up.TotalDays} days", "A restart finishes updates and clears what programs left behind. Shut down does not, as long as Fast startup is on.", "", "");

            var hidden = AppSettings.Current.HiddenAdvice;
            return list.Where(a => !hidden.TryGetValue(a.Key, out var until) || until < DateTime.Now).ToList();
        });
    }

    public static void Hide(Advice a)
    {
        var h = AppSettings.Current.HiddenAdvice;
        foreach (var old in h.Where(x => x.Value < DateTime.Now).Select(x => x.Key).ToList()) h.Remove(old);
        h[a.Key] = DateTime.Now.AddDays(30);
        AppSettings.Save();
    }

    /// <summary>Only while Defender is in use: with another antivirus, or without Defender, the setting means nothing.</summary>
    private static bool TamperOff()
    {
        try
        {
            if (System.Diagnostics.Process.GetProcessesByName("MsMpEng").Length == 0) return false;
            using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows Defender\Features");
            return k?.GetValue("TamperProtection") is 0 or 4;
        }
        catch { return false; }
    }

    private static bool? SecureBoot()
    {
        try { using var k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\SecureBoot\State"); return k?.GetValue("UEFISecureBootEnabled") is int v ? v == 1 : null; }
        catch { return null; }
    }

    // ---- before and after, written by ros-measure.ps1 during the apply and after the first restart

    public static (Measured Before, Measured After)? BeforeAfter()
    {
        try
        {
            static Measured? read(string name)
            {
                using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\ReimaginedOS\" + name);
                return k?.GetValue("Processes") is int p && k.GetValue("Services") is int s && k.GetValue("MemoryMB") is int m && p > 0 && s > 0 && m > 0 ? new Measured(p, s, m) : null;
            }
            return read("Before") is { } b && read("After") is { } a ? (b, a) : null;
        }
        catch { return null; }
    }

    // ---- refresh rates

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DisplayDevice
    {
        public int Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Text;
        public int Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DevMode
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
        public short SpecVersion, DriverVersion, Size, DriverExtra;
        public int Fields, X, Y, Orientation, FixedOutput;
        public short Color, Duplex, YResolution, TTOption, Collate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Form;
        public short LogPixels;
        public int Bits, Width, Height, Flags, Hz, Icm, IcmIntent, Media, Dither, R1, R2, PanX, PanY;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool EnumDisplayDevicesW(string? device, int index, ref DisplayDevice d, int flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern bool EnumDisplaySettingsW(string device, int mode, ref DevMode m);

    /// <summary>The rate each display runs at, and the best one it offers at the same resolution.</summary>
    public static List<(int Number, int Now, int Best)> Displays()
    {
        var list = new List<(int, int, int)>();
        try
        {
            for (int i = 0; i < 16; i++)
            {
                var d = new DisplayDevice { Size = Marshal.SizeOf<DisplayDevice>() };
                if (!EnumDisplayDevicesW(null, i, ref d, 0)) break;
                if ((d.Flags & 1) == 0) continue;
                var now = new DevMode { Size = (short)Marshal.SizeOf<DevMode>() };
                if (!EnumDisplaySettingsW(d.Name, -1, ref now) || now.Hz < 24) continue;
                int best = now.Hz;
                for (int m = 0; ; m++)
                {
                    var mode = new DevMode { Size = (short)Marshal.SizeOf<DevMode>() };
                    if (!EnumDisplaySettingsW(d.Name, m, ref mode)) break;
                    if (mode.Width == now.Width && mode.Height == now.Height && mode.Bits == now.Bits) best = Math.Max(best, mode.Hz);
                }
                list.Add((list.Count + 1, now.Hz, best));
            }
        }
        catch (Exception ex) { LogService.Warn("Displays: " + ex.Message); }
        return list;
    }
}
