// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Graphics adapters from the display class in the registry when DXGI reports none. DXGI hides Microsoft's
// basic adapters (vendor 0x1414), so a PC without its GPU driver yet, or a VM without 3D, showed
// "No graphics adapter was reported" on Home.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using Microsoft.Win32;

namespace ReimaginedOS.ToolBox.Services;

public static partial class HardwareInfo
{
    private static List<GpuInfo> ReadGpusOrRegistry()
    {
        List<GpuInfo> list;
        try { list = ReadGpus(); } catch { list = new List<GpuInfo>(); }
        if (list.Count == 0) { try { list = GpusFromRegistry(); } catch { } }
        return list;
    }

    private static List<GpuInfo> GpusFromRegistry()
    {
        var list = new List<GpuInfo>();
        using var cls = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}");
        if (cls == null) return list;
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var sub in cls.GetSubKeyNames().Where(n => n.Length == 4 && n.All(char.IsDigit)))
        {
            using var k = cls.OpenSubKey(sub);
            if (k?.GetValue("DriverDesc") is not string desc || desc.Length == 0 || !seen.Add(desc)) continue;
            var version = k.GetValue("DriverVersion") as string ?? "";
            DateTime? date = null;
            if (k.GetValue("DriverDate") is string ds &&
                DateTime.TryParseExact(ds, new[] { "M-d-yyyy", "MM-dd-yyyy" }, CultureInfo.InvariantCulture, DateTimeStyles.None, out var d)) date = d;
            ulong mem = k.GetValue("HardwareInformation.qwMemorySize") switch
            {
                long l => (ulong)l,
                byte[] b when b.Length >= 8 => BitConverter.ToUInt64(b, 0),
                _ => k.GetValue("HardwareInformation.MemorySize") switch
                {
                    int i => (uint)i,
                    byte[] b when b.Length >= 4 => BitConverter.ToUInt32(b, 0),
                    _ => 0UL,
                },
            };
            bool basic = desc.StartsWith("Microsoft Basic", StringComparison.OrdinalIgnoreCase);
            list.Add(new GpuInfo(CleanGpuName(desc), mem, mem <= 512UL * 1024 * 1024, version,
                basic ? "No GPU driver installed: Windows uses its basic display driver" : version, basic ? null : date));
        }
        return list.OrderBy(g => g.Integrated).ThenByDescending(g => g.DedicatedBytes).ToList();
    }
}
