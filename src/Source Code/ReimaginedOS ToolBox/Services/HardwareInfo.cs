// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Microsoft.Win32;
using Microsoft.Win32.SafeHandles;

namespace ReimaginedOS.ToolBox.Services;

public sealed record CpuInfo(string Name, string RawName, int Cores, int PerformanceCores, int EfficiencyCores, int Threads, int BaseMHz);
public sealed record GpuInfo(string Name, ulong DedicatedBytes, bool Integrated, string DriverVersion, string DriverLabel, DateTime? DriverDate);
public sealed record MemoryModules(string Type, int SpeedMTs);
public sealed record DriveRow(string Letter, string Label, long TotalBytes, long FreeBytes, string Kind, string Model);
public sealed record MemoryStatus(ulong TotalBytes, ulong AvailableBytes, ulong InstalledBytes)
{
    public ulong InUseBytes => TotalBytes > AvailableBytes ? TotalBytes - AvailableBytes : 0;
    public double Load => TotalBytes == 0 ? 0 : (double)InUseBytes / TotalBytes;
}

public sealed record PcSnapshot(
    string ComputerName, string Model, string Platform, string Windows, string Build, string PowerPlan,
    string ReimaginedVersion, DateTime? ReimaginedApplied,
    CpuInfo? Cpu, List<GpuInfo> Gpus, MemoryModules? Memory, List<DriveRow> Drives);

public static partial class HardwareInfo
{
    private static Task<PcSnapshot>? _snapshot;

    public static Task<PcSnapshot> SnapshotAsync() => _snapshot ??= Task.Run(Read);

    private static PcSnapshot Read()
    {
        var (windows, build) = Safe(ReadWindows, ("Windows", ""));
        var (roVersion, roApplied) = Safe(ReadReimagined, ("", (DateTime?)null));
        var pc = new PcSnapshot(
            Environment.MachineName, Safe(ReadModel, ""), Safe(ReadPlatform, ""), windows, build, Safe(ReadPowerPlan, ""),
            roVersion, roApplied,
            Safe(ReadCpu, null), Safe(ReadGpusOrRegistry, new List<GpuInfo>()), Safe(ReadMemoryModules, null), Safe(ReadDrives, new List<DriveRow>()));
        return App.ArgScreenshot ? Anonymize(pc) : pc;
    }

    private static PcSnapshot Anonymize(PcSnapshot pc) => pc with
    {
        ComputerName = "Your PC name",
        Drives = pc.Drives.Select((d, i) => d with { Label = $"Disk {i + 1}" }).ToList(),
    };

    private static T Safe<T>(Func<T> f, T fallback)
    {
        try { return f(); }
        catch (Exception ex) { LogService.Warn($"System info: {f.Method.Name} failed: {ex.Message}"); return fallback; }
    }

    private static (string, string) ReadWindows()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
        var product = k?.GetValue("ProductName") as string ?? "Windows";
        var buildText = k?.GetValue("CurrentBuildNumber") as string ?? k?.GetValue("CurrentBuild") as string ?? "";
        int build = int.TryParse(buildText, out var b) ? b : Environment.OSVersion.Version.Build;
        if (build >= 22000) product = product.Replace("Windows 10", "Windows 11");
        var display = k?.GetValue("DisplayVersion") as string ?? k?.GetValue("ReleaseId") as string ?? "";
        var ubr = k?.GetValue("UBR") is int u ? u : 0;
        return (display.Length > 0 ? $"{product}, version {display}" : product, $"{build}.{ubr}");
    }

    private static readonly string[] Placeholders =
    {
        "to be filled", "system manufacturer", "system product name", "default string", "o.e.m.", "not applicable",
        "not specified", "type1productconfigid", "none", "invalid", "undefined", "base board",
    };

    private static string CleanOem(object? v)
    {
        var s = (v as string ?? "").Trim();
        return s.Length == 0 || Placeholders.Any(p => s.Contains(p, StringComparison.OrdinalIgnoreCase)) ? "" : s;
    }

    private static readonly (string Prefix, string Short)[] Makers =
    {
        ("ASUSTeK", "ASUS"), ("Micro-Star", "MSI"), ("Hewlett-Packard", "HP"), ("HP", "HP"), ("LENOVO", "Lenovo"),
        ("Dell", "Dell"), ("Gigabyte", "Gigabyte"), ("ASRock", "ASRock"), ("Acer", "Acer"), ("Razer", "Razer"),
        ("Microsoft", "Microsoft"), ("Samsung", "Samsung"), ("Intel", "Intel"), ("Alienware", "Alienware"),
        ("TUXEDO", "TUXEDO"), ("Framework", "Framework"), ("Huawei", "Huawei"), ("Xiaomi", "Xiaomi"),
    };

    private static string ReadModel()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\BIOS");
        var maker = CleanOem(k?.GetValue("SystemManufacturer"));
        var product = CleanOem(k?.GetValue("SystemProductName"));
        var version = CleanOem(k?.GetValue("SystemVersion"));
        if (maker.Equals("LENOVO", StringComparison.OrdinalIgnoreCase) && version.Length > 0) product = version;
        if (product.Length == 0)
        {
            maker = CleanOem(k?.GetValue("BaseBoardManufacturer"));
            product = CleanOem(k?.GetValue("BaseBoardProduct"));
        }
        var shortMaker = Makers.FirstOrDefault(m => maker.StartsWith(m.Prefix, StringComparison.OrdinalIgnoreCase)).Short ?? maker;
        if (product.Length == 0) return shortMaker;
        return product.StartsWith(shortMaker, StringComparison.OrdinalIgnoreCase) ? product : $"{shortMaker} {product}".Trim();
    }

    [LibraryImport("powrprof.dll")]
    private static partial int PowerDeterminePlatformRoleEx(uint version);

    private static string ReadPlatform() => PowerDeterminePlatformRoleEx(2 ) switch
    {
        1 or 3 or 6 => "Desktop",
        2 => "Laptop",
        8 => "Tablet",
        4 or 5 or 7 => "Server",
        _ => "",
    };

    [LibraryImport("powrprof.dll")]
    private static partial uint PowerGetActiveScheme(IntPtr userRootPowerKey, out IntPtr activePolicyGuid);
    [LibraryImport("powrprof.dll")]
    private static partial uint PowerReadFriendlyName(IntPtr rootPowerKey, ref Guid schemeGuid, IntPtr subGroup, IntPtr setting, byte[]? buffer, ref uint bufferSize);
    [LibraryImport("kernel32.dll")]
    private static partial IntPtr LocalFree(IntPtr mem);

    private static string ReadPowerPlan()
    {
        if (PowerGetActiveScheme(IntPtr.Zero, out var p) != 0 || p == IntPtr.Zero) return "";
        try
        {
            var guid = Marshal.PtrToStructure<Guid>(p);
            uint size = 0;
            if (PowerReadFriendlyName(IntPtr.Zero, ref guid, IntPtr.Zero, IntPtr.Zero, null, ref size) != 0 || size == 0) return "";
            var buf = new byte[size];
            if (PowerReadFriendlyName(IntPtr.Zero, ref guid, IntPtr.Zero, IntPtr.Zero, buf, ref size) != 0) return "";
            return Encoding.Unicode.GetString(buf).TrimEnd('\0').Trim();
        }
        finally { LocalFree(p); }
    }

    private static (string, DateTime?) ReadReimagined()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\ReimaginedOS");
        var v = (k?.GetValue("DisplayVersion") as string ?? k?.GetValue("Version") as string ?? "").Trim();
        var a = k?.GetValue("AppliedAt") as string ?? "";
        DateTime? applied = DateTime.TryParseExact(a, "yyyyMMddHHmmss", null, System.Globalization.DateTimeStyles.None, out var d) ? d : null;
        return (v, applied);
    }

    [GeneratedRegex(@"\((R|TM|C)\)", RegexOptions.IgnoreCase)]
    private static partial Regex TrademarkRx();
    [GeneratedRegex(@"\s+(CPU\s+)?@\s*[\d.]+\s*GHz$|\s+\d+-Core Processor$|\s+Processor$|\s+CPU$", RegexOptions.IgnoreCase)]
    private static partial Regex CpuSuffixRx();

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetLogicalProcessorInformationEx(int relationship, IntPtr buffer, ref uint length);

    [LibraryImport("powrprof.dll")]
    private static partial int CallNtPowerInformation(int level, IntPtr input, int inputLength, IntPtr output, int outputLength);

    private static int RatedMhz()
    {
        const int size = 24;
        int count = Environment.ProcessorCount;
        var buf = Marshal.AllocHGlobal(size * count);
        try
        {
            if (CallNtPowerInformation(11 , IntPtr.Zero, 0, buf, size * count) != 0) return 0;
            int max = 0;
            for (int i = 0; i < count; i++) max = Math.Max(max, Marshal.ReadInt32(buf, i * size + 4));
            return max;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    private static CpuInfo? ReadCpu()
    {
        using var k = Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\CentralProcessor\0");
        var raw = (k?.GetValue("ProcessorNameString") as string ?? "").Trim();
        var mhz = Safe(RatedMhz, 0);
        if (mhz <= 0 && k?.GetValue("~MHz") is int m) mhz = m;
        var name = Regex.Replace(CpuSuffixRx().Replace(TrademarkRx().Replace(raw, ""), ""), @"\s{2,}", " ").Trim();

        int cores = 0, threads = 0;
        var classes = new List<byte>();
        uint len = 0;
        GetLogicalProcessorInformationEx(0 , IntPtr.Zero, ref len);
        if (len > 0)
        {
            var buf = Marshal.AllocHGlobal((int)len);
            try
            {
                if (GetLogicalProcessorInformationEx(0, buf, ref len))
                {
                    for (long off = 0; off < len;)
                    {
                        var rec = buf + (nint)off;
                        int size = Marshal.ReadInt32(rec, 4);
                        if (size <= 0) break;
                        if (Marshal.ReadInt32(rec, 0) == 0)
                        {
                            cores++;
                            classes.Add(Marshal.ReadByte(rec, 9));
                            int groups = Marshal.ReadInt16(rec, 30);
                            for (int g = 0; g < groups; g++)
                                threads += BitOperations((ulong)Marshal.ReadInt64(rec, 32 + g * 16));
                        }
                        off += size;
                    }
                }
            }
            finally { Marshal.FreeHGlobal(buf); }
        }
        if (cores == 0) { cores = 0; threads = Environment.ProcessorCount; }

        int p = 0, e = 0;
        if (classes.Count > 0 && classes.Max() != classes.Min()) { var top = classes.Max(); p = classes.Count(c => c == top); e = classes.Count - p; }
        if (raw.Length == 0 && cores == 0) return null;
        return new CpuInfo(name.Length > 0 ? name : raw, raw, cores, p, e, threads, mhz);
    }

    private static int BitOperations(ulong v) => System.Numerics.BitOperations.PopCount(v);

    [ComImport, Guid("770aae78-f26f-4dba-a829-253c83d1b387"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDXGIFactory1
    {
        void SetPrivateData(); void SetPrivateDataInterface(); void GetPrivateData(); void GetParent();
        void EnumAdapters(); void MakeWindowAssociation(); void GetWindowAssociation(); void CreateSwapChain(); void CreateSoftwareAdapter();
        [PreserveSig] int EnumAdapters1(uint index, [MarshalAs(UnmanagedType.Interface)] out IDXGIAdapter1? adapter);
    }

    [ComImport, Guid("29038f61-3839-4626-91fd-086879011a05"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDXGIAdapter1
    {
        void SetPrivateData(); void SetPrivateDataInterface(); void GetPrivateData(); void GetParent();
        void EnumOutputs(); void GetDesc();
        [PreserveSig] int CheckInterfaceSupport(ref Guid iid, out long umdVersion);
        [PreserveSig] int GetDesc1(out DxgiAdapterDesc1 desc);
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct DxgiAdapterDesc1
    {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
        public uint VendorId, DeviceId, SubSysId, Revision;
        public UIntPtr DedicatedVideoMemory, DedicatedSystemMemory, SharedSystemMemory;
        public uint LuidLow; public int LuidHigh;
        public uint Flags;
    }

    [DllImport("dxgi.dll")]
    private static extern int CreateDXGIFactory1(ref Guid riid, [MarshalAs(UnmanagedType.Interface)] out IDXGIFactory1? factory);

    private static List<GpuInfo> ReadGpus()
    {
        var list = new List<GpuInfo>();
        var iid = typeof(IDXGIFactory1).GUID;
        if (CreateDXGIFactory1(ref iid, out var factory) < 0 || factory == null) return list;
        var seen = new HashSet<(uint, int)>();
        try
        {
            for (uint i = 0; factory.EnumAdapters1(i, out var a) >= 0 && a != null; i++)
            {
                try
                {
                    if (a.GetDesc1(out var d) < 0) continue;
                    if ((d.Flags & 2) != 0 || d.VendorId == 0x1414 || !seen.Add((d.LuidLow, d.LuidHigh))) continue;
                    var devIid = new Guid("54ec77fa-1377-44e6-8c32-88fd5f44c84c");
                    string version = a.CheckInterfaceSupport(ref devIid, out var umd) >= 0
                        ? $"{(umd >> 48) & 0xFFFF}.{(umd >> 32) & 0xFFFF}.{(umd >> 16) & 0xFFFF}.{umd & 0xFFFF}" : "";
                    var (regVersion, date, regMemory) = DriverFromRegistry(d.VendorId, d.DeviceId, version);
                    if (version.Length == 0) version = regVersion;
                    ulong dedicated = Math.Max(d.DedicatedVideoMemory.ToUInt64(), regMemory);
                    list.Add(new GpuInfo(CleanGpuName(d.Description), dedicated, dedicated <= 512UL * 1024 * 1024,
                        version, DriverLabel(d.VendorId, version), date));
                }
                finally { Marshal.FinalReleaseComObject(a); }
            }
        }
        finally { Marshal.FinalReleaseComObject(factory); }
        return list.OrderBy(g => g.Integrated).ThenByDescending(g => g.DedicatedBytes).ToList();
    }

    private static string CleanGpuName(string s) => Regex.Replace(TrademarkRx().Replace(s ?? "", ""), @"\s{2,}", " ").Trim();

    private static string DriverLabel(uint vendor, string version)
    {
        if (vendor == 0x10DE)
        {
            var digits = string.Concat(version.Split('.').Skip(2));
            if (digits.Length >= 5) { var t = digits[^5..]; return $"{t[..3]}.{t[3..]}"; }
        }
        return version;
    }

    private static (string Version, DateTime? Date, ulong Memory) DriverFromRegistry(uint vendor, uint device, string umdVersion)
    {
        using var cls = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}");
        if (cls == null) return ("", null, 0);
        var id = $"ven_{vendor:x4}&dev_{device:x4}";
        (string, DateTime?, ulong)? best = null;
        foreach (var sub in cls.GetSubKeyNames().Where(n => n.Length == 4 && n.All(char.IsDigit)))
        {
            try
            {
                using var k = cls.OpenSubKey(sub);
                if (k?.GetValue("MatchingDeviceId") is not string match || !match.Contains(id, StringComparison.OrdinalIgnoreCase)) continue;
                var ver = k.GetValue("DriverVersion") as string ?? "";
                DateTime? date = DateTime.TryParseExact(k.GetValue("DriverDate") as string ?? "", new[] { "M-d-yyyy", "MM-dd-yyyy" },
                    System.Globalization.CultureInfo.InvariantCulture, System.Globalization.DateTimeStyles.None, out var dt) ? dt : null;
                ulong mem = k.GetValue("HardwareInformation.qwMemorySize") is long q && q > 0 ? (ulong)q : 0;
                if (best == null || ver == umdVersion) best = (ver, date, mem);
                if (ver == umdVersion) break;
            }
            catch (System.Security.SecurityException) { }
            catch (UnauthorizedAccessException) { }
        }
        return best ?? ("", null, 0);
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MemoryStatusEx
    {
        public uint Length, MemoryLoad;
        public ulong TotalPhys, AvailPhys, TotalPageFile, AvailPageFile, TotalVirtual, AvailVirtual, AvailExtendedVirtual;
    }

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GlobalMemoryStatusEx(ref MemoryStatusEx status);
    [LibraryImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetPhysicallyInstalledSystemMemory(out ulong kilobytes);

    public static MemoryStatus? ReadMemoryStatus()
    {
        var s = new MemoryStatusEx { Length = (uint)Marshal.SizeOf<MemoryStatusEx>() };
        if (!GlobalMemoryStatusEx(ref s)) return null;
        ulong installed = GetPhysicallyInstalledSystemMemory(out var kb) ? kb * 1024 : 0;
        return new MemoryStatus(s.TotalPhys, s.AvailPhys, installed);
    }

    [LibraryImport("kernel32.dll")]
    private static partial uint GetSystemFirmwareTable(uint provider, uint id, byte[]? buffer, uint size);

    private static MemoryModules? ReadMemoryModules()
    {
        const uint Rsmb = 0x52534D42;
        var size = GetSystemFirmwareTable(Rsmb, 0, null, 0);
        if (size == 0) return null;
        var raw = new byte[size];
        if (GetSystemFirmwareTable(Rsmb, 0, raw, size) == 0 || raw.Length < 8) return null;
        int end = Math.Min(raw.Length, 8 + BitConverter.ToInt32(raw, 4));
        int speed = 0; byte type = 0;
        for (int i = 8; i + 4 <= end;)
        {
            byte t = raw[i], len = raw[i + 1];
            if (len < 4 || t == 127) break;
            if (t == 17 && i + len <= end)
            {
                int sizeField = len > 0x0D ? BitConverter.ToUInt16(raw, i + 0x0C) : 0;
                if (sizeField != 0 && sizeField != 0xFFFF)
                {
                    if (len > 0x12 && type == 0) type = raw[i + 0x12];
                    int configured = len >= 0x22 ? BitConverter.ToUInt16(raw, i + 0x20) : 0;
                    if (configured == 0xFFFF && len >= 0x5C) configured = BitConverter.ToInt32(raw, i + 0x58);
                    int rated = len >= 0x17 ? BitConverter.ToUInt16(raw, i + 0x15) : 0;
                    if (rated == 0xFFFF && len >= 0x58) rated = BitConverter.ToInt32(raw, i + 0x54);
                    speed = Math.Max(speed, configured > 0 ? configured : rated);
                }
            }
            int j = i + len;
            while (j + 1 < end && (raw[j] != 0 || raw[j + 1] != 0)) j++;
            i = j + 2;
        }
        var name = type switch
        {
            0x12 => "DDR", 0x13 => "DDR2", 0x18 => "DDR3", 0x1A => "DDR4", 0x1B => "LPDDR", 0x1C => "LPDDR2",
            0x1D => "LPDDR3", 0x1E => "LPDDR4", 0x22 => "DDR5", 0x23 => "LPDDR5", _ => "",
        };
        return name.Length == 0 && speed == 0 ? null : new MemoryModules(name, speed);
    }

    [LibraryImport("kernel32.dll", EntryPoint = "CreateFileW", StringMarshalling = StringMarshalling.Utf16, SetLastError = true)]
    private static partial SafeFileHandle CreateFile(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);

    [LibraryImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool DeviceIoControl(SafeFileHandle device, uint code, byte[]? input, int inputSize, byte[] output, int outputSize, out int returned, IntPtr overlapped);

    private static SafeFileHandle OpenQueryOnly(string path) => CreateFile(path, 0, 3 , IntPtr.Zero, 3 , 0, IntPtr.Zero);

    private static List<DriveRow> ReadDrives()
    {
        var rows = new List<DriveRow>();
        var disks = new Dictionary<int, (string Kind, string Model)>();
        foreach (var d in DriveInfo.GetDrives())
        {
            try
            {
                if (d.DriveType != DriveType.Fixed || !d.IsReady) continue;
                var letter = d.Name.TrimEnd('\\');
                string kind = "", model = "";
                var disk = DiskNumber(letter);
                if (disk is int n)
                {
                    if (!disks.TryGetValue(n, out var info)) disks[n] = info = DescribeDisk(n);
                    (kind, model) = info;
                }
                rows.Add(new DriveRow(letter, d.VolumeLabel, d.TotalSize, d.AvailableFreeSpace, kind, model));
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
        var sys = Path.GetPathRoot(Environment.SystemDirectory)?.TrimEnd('\\') ?? "C:";
        return rows.OrderBy(r => !r.Letter.Equals(sys, StringComparison.OrdinalIgnoreCase)).ThenBy(r => r.Letter).ToList();
    }

    private static int? DiskNumber(string letter)
    {
        using var h = OpenQueryOnly(@"\\.\" + letter);
        if (h.IsInvalid) return null;
        var outBuf = new byte[256];
        if (!DeviceIoControl(h, 0x00560000, null, 0, outBuf, outBuf.Length, out _, IntPtr.Zero)) return null;
        return BitConverter.ToInt32(outBuf, 0) >= 1 ? BitConverter.ToInt32(outBuf, 8) : null;
    }

    private static (string Kind, string Model) DescribeDisk(int number)
    {
        using var h = OpenQueryOnly(@"\\.\PhysicalDrive" + number);
        if (h.IsInvalid) return ("", "");
        const uint QueryProperty = 0x002D1400;
        var query = new byte[12];

        var dev = new byte[1024];
        int bus = -1; string model = "";
        if (DeviceIoControl(h, QueryProperty, query, query.Length, dev, dev.Length, out var got, IntPtr.Zero) && got >= 36)
        {
            bus = BitConverter.ToInt32(dev, 28);
            string str(int at) { var o = BitConverter.ToInt32(dev, at); if (o <= 0 || o >= got) return ""; int e = o; while (e < got && dev[e] != 0) e++; return Encoding.ASCII.GetString(dev, o, e - o).Trim(); }
            var vendor = str(12); var product = str(16);
            model = (product.StartsWith(vendor, StringComparison.OrdinalIgnoreCase) || vendor.Equals("NVMe", StringComparison.OrdinalIgnoreCase) ? product : $"{vendor} {product}").Trim();
        }

        bool? seek = null;
        BitConverter.GetBytes(7).CopyTo(query, 0);
        var sp = new byte[12];
        if (DeviceIoControl(h, QueryProperty, query, query.Length, sp, sp.Length, out var got2, IntPtr.Zero) && got2 >= 9) seek = sp[8] != 0;

        var kind = bus switch
        {
            17 => "NVMe SSD",
            7 => seek == true ? "USB hard disk" : seek == false ? "USB SSD" : "USB drive",
            12 => "SD card",
            13 => "eMMC",
            19 => "UFS",
            16 => "Storage Spaces",
            8 => "RAID",
            14 or 15 => "Virtual disk",
            _ => seek == true ? "Hard disk" : seek == false ? "SSD" : "",
        };
        return (kind, model);
    }

    [LibraryImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetSystemTimes(out long idle, out long kernel, out long user);

    private static long _lastIdle, _lastTotal;

    public static double? SampleCpuLoad()
    {
        if (!GetSystemTimes(out var idle, out var kernel, out var user)) return null;
        long total = kernel + user;
        long dIdle = idle - _lastIdle, dTotal = total - _lastTotal;
        bool first = _lastTotal == 0;
        _lastIdle = idle; _lastTotal = total;
        if (first || dTotal <= 0) return null;
        return Math.Clamp(1.0 - (double)dIdle / dTotal, 0, 1);
    }

    public static string Bytes(double b)
    {
        string[] u = { "bytes", "KB", "MB", "GB", "TB", "PB" };
        int i = 0;
        while (b >= 1000 && i < u.Length - 1) { b /= 1024; i++; }
        return i == 0 ? $"{b:0} {u[i]}" : b < 10 ? $"{b:0.##} {u[i]}" : b < 100 ? $"{b:0.#} {u[i]}" : $"{b:0} {u[i]}";
    }

    public static string Capacity(double b)
    {
        double gb = b / (1024.0 * 1024 * 1024);
        if (gb < 1) return Bytes(b);
        double half = Math.Round(gb * 2) / 2;
        return Math.Abs(half - gb) / gb < 0.03 ? $"{half:0.#} GB" : Bytes(b);
    }
}
