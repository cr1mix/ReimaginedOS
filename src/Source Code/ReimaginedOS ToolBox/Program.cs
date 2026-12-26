// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Threading;
using Microsoft.UI.Dispatching;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox;

public static class Program
{
    [DllImport("Microsoft.ui.xaml.dll")]
    private static extern void XamlCheckProcessRequirements();

    [STAThread]
    private static int Main(string[] args)
    {
        var argv = args.Select(a => a.ToLowerInvariant()).ToArray();
        App.ParseArgs(argv);
        AppSettings.Load();
        if (App.ArgSimulate) AppSettings.Current.SimulationMode = true;

        if (argv.Contains("--dump-catalog")) return DumpCatalog();
        if (argv.Contains("--verify-status")) return VerifyStatus();
        if (argv.Contains("--selftest")) return SelfTest.Run(argv);
        if (argv.Contains("--record-state")) return Baseline.RecordFromTask();

        if (Elevation.AnotherInstanceRunning()) return 0;

        if (!Elevation.IsAdmin && !App.ArgNoElevate && !argv.Contains("--elevated-relaunch"))
        {
            if (Elevation.TryRelaunchElevated(args.Append("--elevated-relaunch"))) return 0;
            LogService.Warn("Administrator rights declined - ToolBox runs read-only (status only).");
        }

        Elevation.ClaimInstance();
        _ = HardwareInfo.SnapshotAsync();
        _ = Pack.EnsureAsync();

        XamlCheckProcessRequirements();
        WinRT.ComWrappersSupport.InitializeComWrappers();
        Microsoft.UI.Xaml.Application.Start(p =>
        {
            SynchronizationContext.SetSynchronizationContext(new DispatcherQueueSynchronizationContext(DispatcherQueue.GetForCurrentThread()));
            _ = new App();
        });
        return 0;
    }

    private static int DumpCatalog()
    {
        Catalog.Load();
        var rows = Catalog.All.Select(t => new
        {
            t.Id, t.Title, Kind = t.Kind.ToString(), t.Risk, t.OnText, t.OffText, t.DefaultIsOn,
            Actions = t.Actions.Select(a => a.Label + (a.IsInteractive ? " [console]" : "") + (a.SupportsSilent ? "" : " [no /silent]")),
        });
        Directory.CreateDirectory(AppSettings.Folder);
        File.WriteAllText(Path.Combine(AppSettings.Folder, "catalog.json"), JsonSerializer.Serialize(rows, new JsonSerializerOptions { WriteIndented = true }));
        return 0;
    }

    private static int VerifyStatus()
    {
        Catalog.Load();
        var report = StatusService.VerifyAsync().GetAwaiter().GetResult();
        Directory.CreateDirectory(AppSettings.Folder);
        File.WriteAllText(Path.Combine(AppSettings.Folder, "status-check.txt"), report);
        return report.StartsWith("All ", StringComparison.Ordinal) ? 0 : 1;
    }
}
