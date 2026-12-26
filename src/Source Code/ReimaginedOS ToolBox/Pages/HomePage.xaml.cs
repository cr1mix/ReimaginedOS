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
    private bool _narrow, _wide = true;
    private int _cols = 4;

    public HomePage()
    {
        InitializeComponent();
        Body.SizeChanged += (_, e) => Relayout(e.NewSize.Width);
        var hour = DateTime.Now.Hour;
        Greeting.Text = hour is >= 5 and < 12 ? "Good morning" : hour is >= 12 and < 18 ? "Good afternoon" : "Good evening";
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        LiveStats.Updated += OnLive;
        LiveStats.Start(ping: false);
        ShowBackups();
        ShowResult();
        ShowLastGame();
        _ = ShowAdviceAsync();
        _ = ShowChangedAsync();
        try { Show(await HardwareInfo.SnapshotAsync()); }
        catch (Exception ex) { LogService.Warn("System info: " + ex.Message); }
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e) { LiveStats.Updated -= OnLive; LiveStats.Stop(ping: false); }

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
        SpecLine.Text = string.Join(", ", new[] { pc.Cpu?.Name ?? "", pc.Gpus.FirstOrDefault()?.Name ?? "", installed > 0 ? HardwareInfo.Capacity(installed) + " memory" : "" }.Where(s => s.Length > 0));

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

    private void OnLive(LiveSample s)
    {
        var h = LiveStats.History;
        if (h.Count == 0) return;
        DispatcherQueue.TryEnqueue(() =>
        {
            LiveTiles.Cpu(CpuLive, s, h);
            LiveTiles.Gpu(GpuLive, s, h);
            LiveTiles.Memory(MemLive, s, h);
            LiveTiles.Network(NetLive, s, h);
        });
    }

    private async Task ShowAdviceAsync()
    {
        List<Advice> list;
        try { list = await Advisor.ReadAsync(); }
        catch (Exception ex) { LogService.Warn("Suggestions: " + ex.Message); list = new(); }
        AdviceRows.Children.Clear();
        AdviceHeader.Text = list.Count == 0 ? "All good" : list.Count == 1 ? "Worth doing" : $"Worth doing ({list.Count})";
        if (list.Count == 0)
            AdviceRows.Children.Add(new SettingsCard { Glyph = "\uE73E", Header = "Nothing needs you right now", Description = "Refresh rates, driver age, free space, Secure Boot and the switches of ReimaginedOS were checked." });
        foreach (var a in list)
        {
            var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            if (a.Button.Length > 0)
            {
                var go = new Button { Content = a.Button };
                go.Click += (_, _) => { if (a.Target.Contains(':') && !a.Target.StartsWith("cat:")) ScriptRunner.OpenUrl(a.Target); else App.Window?.NavigateTo(a.Target); };
                buttons.Children.Add(go);
            }
            var card = new SettingsCard { Glyph = a.Glyph, Header = a.Title, Description = a.Text, Content = buttons };
            var hide = new Button { Content = new FontIcon { Glyph = "\uE711", FontSize = 12 }, Padding = new Thickness(8), Style = Ui.Style("SubtleButton") };
            ToolTipService.SetToolTip(hide, "Hide this for 30 days");
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetName(hide, "Hide for 30 days: " + a.Title);
            hide.Click += (_, _) => { Advisor.Hide(a); AdviceRows.Children.Remove(card); if (AdviceRows.Children.Count == 0) _ = ShowAdviceAsync(); };
            buttons.Children.Add(hide);
            AdviceRows.Children.Add(card);
        }
    }

    private void ShowResult()
    {
        if (Advisor.BeforeAfter() is not { } r) return;
        ResultPanel.Visibility = Visibility.Visible;
        ResultGrid.Children.Clear();
        void add(int col, string title, double before, double after, Func<double, string> text)
        {
            var p = new StackPanel { Spacing = 2 };
            p.Children.Add(new TextBlock { Text = title, Style = Ui.Style("SecondaryCaption") });
            p.Children.Add(new TextBlock { Text = text(after), Style = Ui.Style("TitleTextBlockStyle") });
            var change = (after - before) / before * 100;
            p.Children.Add(new TextBlock { Text = $"was {text(before)}" + (Math.Abs(change) >= 1 ? $" ({(change < 0 ? "−" : "+")}{Math.Abs(change):0} %)" : ""), Style = Ui.Style(change < 0 ? "SuccessCaption" : "SecondaryCaption") });
            Grid.SetColumn(p, col);
            ResultGrid.Children.Add(p);
        }
        add(0, "Running processes", r.Before.Processes, r.After.Processes, v => $"{v:0}");
        add(1, "Running services", r.Before.Services, r.After.Services, v => $"{v:0}");
        add(2, "Memory in use", r.Before.MemoryMB, r.After.MemoryMB, v => $"{v / 1024:0.0} GB");
    }

    private Game? _last;

    private async void ShowLastGame()
    {
        if (GameStore.Current.Sessions.FirstOrDefault() is not { } s) return;
        LastPanel.Visibility = Visibility.Visible;
        LastCard.Header = $"{s.Game}, {GameSession.Duration(TimeSpan.FromSeconds(s.Seconds))}";
        LastCard.Description = GamesPage.Describe(s);
        if (s.Fps is int fps) LastCard.Header += $", {fps} FPS (1% low {s.FpsLow})";
        _last = (await Task.Run(GameLibrary.Find)).FirstOrDefault(g => g.Id == s.GameId);
        if (_last != null) PlayText.Text = "Play " + _last.Name;
    }

    private void Play_Click(object sender, RoutedEventArgs e)
    {
        if (_last != null && GameSession.State == GameSession.Phase.Idle) GameSession.Start(_last);
        App.Window?.NavigateTo("games");
    }

    private void Games_Click(object sender, RoutedEventArgs e) => App.Window?.NavigateTo("games");
    private void Monitor_Click(object sender, RoutedEventArgs e) => App.Window?.NavigateTo("monitor");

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
        bool narrow = width < 640, wide = width >= 760;
        if (narrow != _narrow)
        {
            _narrow = narrow;
            TileGrid.ColumnDefinitions[1].Width = narrow ? new GridLength(0) : new GridLength(1, GridUnitType.Star);
            TileGrid.ColumnSpacing = narrow ? 0 : 8;
            Grid.SetRow(MemTile, narrow ? 1 : 0);
            Grid.SetColumn(MemTile, narrow ? 0 : 1);
        }
        int cols = width >= 760 ? 4 : 2;
        if (cols != _cols)
        {
            _cols = cols;
            var tiles = new FrameworkElement[] { CpuLive, GpuLive, MemLive, NetLive };
            for (int i = 0; i < 4; i++)
            {
                LiveGrid.ColumnDefinitions[i].Width = i < cols ? new GridLength(1, GridUnitType.Star) : new GridLength(0);
                Grid.SetRow(tiles[i], i / cols);
                Grid.SetColumn(tiles[i], i % cols);
            }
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
