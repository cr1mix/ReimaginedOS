// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class HomePage : Page
{
    private readonly DispatcherTimer _live = new() { Interval = TimeSpan.FromSeconds(1) };
    private bool _narrow, _wide = true;

    public HomePage()
    {
        InitializeComponent();
        _live.Tick += (_, _) => { _live.Interval = TimeSpan.FromSeconds(2); UpdateLive(); };
        Body.SizeChanged += (_, e) => Relayout(e.NewSize.Width);
        Unloaded += (_, _) => _live.Stop();
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        HardwareInfo.SampleCpuLoad();
        UpdateLive();
        _live.Start();
        ShowBackups();
        _ = ShowChangedAsync();
        try { Show(await HardwareInfo.SnapshotAsync()); }
        catch (Exception ex) { LogService.Warn("System info: " + ex.Message); }
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e) => _live.Stop();

    private void Show(PcSnapshot pc)
    {
        DeviceLine.Text = pc.ReimaginedVersion.Length > 0
            ? $"ReimaginedOS {pc.ReimaginedVersion}" + (pc.ReimaginedApplied is DateTime at ? $", applied {at:d MMMM yyyy}" : "")
            : pc.Windows;

        if (pc.Cpu is { } cpu)
        {
            CpuName.Text = cpu.Name;
            var cores = cpu.Cores > 0 ? Plural(cpu.Cores, "core") : "";
            if (cpu.PerformanceCores > 0 && cpu.EfficiencyCores > 0)
                cores += $" ({cpu.PerformanceCores} performance, {cpu.EfficiencyCores} efficient)";
            var parts = new[] { cores, cpu.Threads > 0 ? Plural(cpu.Threads, "thread") : "" }.Where(s => s.Length > 0);
            SetOrHide(CpuCores, string.Join(", ", parts));
            SetOrHide(CpuClock, cpu.BaseMHz > 0 ? $"Base speed {cpu.BaseMHz / 1000.0:0.0#} GHz" : "");
        }
        else { CpuName.Text = "Processor details are not available"; SetOrHide(CpuCores, ""); SetOrHide(CpuClock, ""); }

        var mem = HardwareInfo.ReadMemoryStatus();
        ulong installed = mem is { InstalledBytes: > 0 } ? mem.InstalledBytes : mem?.TotalBytes ?? 0;
        MemTotal.Text = installed > 0 ? HardwareInfo.Capacity(installed) : "Memory details are not available";
        var type = pc.Memory is { } m
            ? string.Join(", ", new[] { m.Type, m.SpeedMTs > 0 ? $"{m.SpeedMTs} MT/s" : "" }.Where(s => s.Length > 0))
            : "";
        SetOrHide(MemType, type);

        GpuRows.Children.Clear();
        if (pc.Gpus.Count == 0) GpuRows.Children.Add(Secondary("No graphics adapter was reported."));
        for (int i = 0; i < pc.Gpus.Count; i++)
        {
            var g = pc.Gpus[i];
            if (i > 0) GpuRows.Children.Add(Divider());
            var driver = g.DriverLabel.Length > 0 ? "Driver " + g.DriverLabel : "";
            if (g.DriverDate is DateTime d) driver += (driver.Length > 0 ? ", " : "Driver ") + $"released {d:d MMMM yyyy}";
            GpuRows.Children.Add(Row(g.Name, driver,
                g.Integrated ? "Shared" : HardwareInfo.Capacity(g.DedicatedBytes),
                g.Integrated ? "uses system memory" : "dedicated memory", null));
        }

        DriveRows.Children.Clear();
        if (pc.Drives.Count == 0) DriveRows.Children.Add(Secondary("No fixed drive was reported."));
        for (int i = 0; i < pc.Drives.Count; i++)
        {
            var dr = pc.Drives[i];
            if (i > 0) DriveRows.Children.Add(Divider());
            var name = $"{(dr.Label.Length > 0 ? dr.Label : "Local Disk")} ({dr.Letter})";
            var detail = string.Join(", ", new[] { dr.Kind, dr.Model }.Where(s => s.Length > 0));
            double used = dr.TotalBytes > 0 ? 1.0 - (double)dr.FreeBytes / dr.TotalBytes : 0;
            DriveRows.Children.Add(Row(name, detail, HardwareInfo.Bytes(dr.FreeBytes) + " free", "of " + HardwareInfo.Bytes(dr.TotalBytes), used));
        }

        WindowsRows.Children.Clear();
        WindowsRows.RowDefinitions.Clear();
        var rows = new List<(string, string)> { ("Edition", pc.Windows) };
        if (pc.Model.Length > 0) rows.Add(("Model", pc.Model));
        if (pc.Build.Length > 0) rows.Add(("OS build", pc.Build));
        if (pc.Platform.Length > 0) rows.Add(("Device type", pc.Platform));
        rows.Add(("Power plan", pc.PowerPlan.Length > 0 ? pc.PowerPlan : "Not reported"));
        if (pc.ReimaginedVersion.Length > 0)
            rows.Add(("ReimaginedOS", pc.ReimaginedVersion + (pc.ReimaginedApplied is DateTime ap ? $", applied {ap:d MMMM yyyy}" : "")));
        foreach (var (k, v) in rows)
        {
            WindowsRows.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            int r = WindowsRows.RowDefinitions.Count - 1;
            var key = new TextBlock { Text = k, Style = Ui.Style("SecondaryText") };
            var val = new TextBlock { Text = v, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
            Grid.SetRow(key, r);
            Grid.SetRow(val, r); Grid.SetColumn(val, 1);
            WindowsRows.Children.Add(key);
            WindowsRows.Children.Add(val);
        }
    }

    private void UpdateLive()
    {
        CpuRing.Value = HardwareInfo.SampleCpuLoad() ?? CpuRing.Value;
        var mem = HardwareInfo.ReadMemoryStatus();
        if (mem == null || mem.TotalBytes == 0) { MemRing.Value = null; SetOrHide(MemUse, ""); return; }
        MemRing.Value = mem.Load;
        MemUse.Text = $"{HardwareInfo.Bytes(mem.InUseBytes)} in use of {HardwareInfo.Bytes(mem.TotalBytes)} usable";
        MemUse.Visibility = Visibility.Visible;
    }

    private static FrameworkElement Row(string title, string detail, string figure, string figureCaption, double? bar)
    {
        var g = new Grid { ColumnSpacing = 16, RowSpacing = 8, Padding = new Thickness(0, 4, 0, 4) };
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        g.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var left = new StackPanel { Spacing = 2 };
        left.Children.Add(new TextBlock { Text = title, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true });
        if (detail.Length > 0) left.Children.Add(new TextBlock { Text = detail, Style = Ui.Style("SecondaryCaption"), IsTextSelectionEnabled = true });
        g.Children.Add(left);

        var right = new StackPanel { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Center };
        right.Children.Add(new TextBlock { Text = figure, Style = Ui.Style("BodyStrongTextBlockStyle"), HorizontalAlignment = HorizontalAlignment.Right });
        right.Children.Add(new TextBlock { Text = figureCaption, Style = Ui.Style("SecondaryCaption"), HorizontalAlignment = HorizontalAlignment.Right });
        Grid.SetColumn(right, 1);
        g.Children.Add(right);

        if (bar is double v)
        {
            var b = new UsageBar { Value = v, Margin = new Thickness(0, 2, 0, 0) };
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(b, $"{title}: {v:P0} used");
            Grid.SetRow(b, 1);
            Grid.SetColumnSpan(b, 2);
            g.Children.Add(b);
        }
        return g;
    }

    private static FrameworkElement Divider() => new Border { Style = Ui.Style("RowDivider") };

    private static TextBlock Secondary(string text) => new() { Text = text, Style = Ui.Style("SecondaryText") };

    private static void SetOrHide(TextBlock t, string text)
    {
        t.Text = text;
        t.Visibility = text.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private static string Plural(int n, string word) => $"{n} {word}{(n == 1 ? "" : "s")}";

    private void Relayout(double width)
    {
        bool narrow = width < 640, wide = width >= 560;
        if (narrow != _narrow)
        {
            _narrow = narrow;
            TileGrid.ColumnDefinitions[1].Width = narrow ? new GridLength(0) : new GridLength(1, GridUnitType.Star);
            TileGrid.ColumnSpacing = narrow ? 0 : 8;
            Grid.SetRow(MemTile, narrow ? 1 : 0);
            Grid.SetColumn(MemTile, narrow ? 0 : 1);
        }
        if (wide != _wide)
        {
            _wide = wide;
            Grid.SetRow(HeroButtons, wide ? 0 : 1);
            Grid.SetColumn(HeroButtons, wide ? 2 : 1);
        }
    }

    private async Task ShowChangedAsync()
    {
        await StatusService.WarmUpAsync();
        var toggles = Catalog.All.Where(t => t.IsToggle && t.DefaultIsOn.HasValue && t.HasStatus && t.Status != "unknown").ToList();
        int changed = toggles.Count(t => t.IsChanged);
        ChangedCard.Description = changed switch
        {
            0 => $"All {toggles.Count} toggles with a known default are at the Windows default.",
            1 => $"1 of {toggles.Count} toggles is set differently from Windows. Select to see it.",
            _ => $"{changed} of {toggles.Count} toggles are set differently from Windows. Select to see them.",
        };
    }

    private void ShowBackups()
    {
        var b = TuningReport.Backups();
        int saved = b.Count(x => x.Exists);
        var at = TuningReport.ReadAutotune();
        var tune = at == null ? "" : !string.IsNullOrEmpty(at.RolledBack) ? " Hardware auto-tune was rolled back." : " Hardware auto-tune is verified.";
        BackupsCard.Description = $"{saved} of {b.Count} backups are saved on this PC.{tune}";
    }

    private void Changed_Click(object sender, RoutedEventArgs e) => App.Window?.ShowChanged();
    private void Backups_Click(object sender, RoutedEventArgs e) => App.Window?.NavigateTo("recovery");
    private void Discord_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl(Brand.Discord);

    private async void RestorePoint_Click(object sender, RoutedEventArgs e)
    {
        var a = Catalog.All.FirstOrDefault(t => t.Id == "Extras/Create-Restore-Point")?.Actions.FirstOrDefault();
        if (a != null) await TweakActions.RunActionAsync(a);
        else App.Window?.ShowNotice("Not available", "Restore point creation is missing from this ToolBox.", InfoBarSeverity.Warning);
    }
}
