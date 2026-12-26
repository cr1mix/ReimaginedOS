// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class MonitorPage : Page
{
    private Dictionary<int, ProcessRow> _before = new();
    private DateTime _beforeAt;
    private int _round;
    private bool? _narrow;
    private readonly List<TextBlock[]> _rows = new();

    public MonitorPage()
    {
        InitializeComponent();
        Body.SizeChanged += (_, e) => Relayout(e.NewSize.Width < 640);
        for (int i = 0; i < 10; i++)
        {
            Apps.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var row = new[] { new TextBlock { TextTrimming = TextTrimming.CharacterEllipsis }, new TextBlock { TextAlignment = TextAlignment.Right }, new TextBlock { TextAlignment = TextAlignment.Right, Style = Ui.Style("SecondaryText"), TextWrapping = TextWrapping.NoWrap } };
            for (int c = 0; c < 3; c++) { Grid.SetRow(row[c], i); Grid.SetColumn(row[c], c); Apps.Children.Add(row[c]); }
            _rows.Add(row);
        }
        _rows[0][0].Text = "Measuring…";
    }

    protected override void OnNavigatedTo(NavigationEventArgs e) { LiveStats.Updated += OnLive; LiveStats.Start(ping: true); }
    protected override void OnNavigatedFrom(NavigationEventArgs e) { LiveStats.Updated -= OnLive; LiveStats.Stop(ping: true); }

    private void OnLive(LiveSample s)
    {
        var h = LiveStats.History;
        if (h.Count == 0) return;
        var top = _round++ % 2 == 0 ? TopApps() : null;
        DispatcherQueue.TryEnqueue(() =>
        {
            LiveTiles.Cpu(CpuTile, s, h);
            LiveTiles.Gpu(GpuTile, s, h);
            LiveTiles.Memory(MemTile, s, h);
            LiveTiles.Ping(PingTile, s, h);
            LiveTiles.Network(NetTile, s, h);
            if (top != null) ShowApps(top);
        });
    }

    private List<(string Name, double Cpu, ulong Memory)>? TopApps()
    {
        var now = LiveStats.Processes();
        var at = DateTime.UtcNow;
        var (before, span) = (_before, (at - _beforeAt).TotalSeconds);
        _before = now.ToDictionary(p => p.Pid);
        _beforeAt = at;
        if (before.Count == 0) return null;
        double total = span * TimeSpan.TicksPerSecond * Environment.ProcessorCount;
        return now.GroupBy(p => p.Name, StringComparer.OrdinalIgnoreCase)
            .Select(g => (g.Key, g.Sum(p => before.TryGetValue(p.Pid, out var b) && b.Created == p.Created ? Math.Max(0, p.CpuTicks - b.CpuTicks) : 0) / total, (ulong)g.Sum(p => (long)p.Memory)))
            .OrderByDescending(x => x.Item2 * 100 + x.Item3 / 1e9 * 2).Take(10).ToList();
    }

    private void ShowApps(List<(string Name, double Cpu, ulong Memory)> top)
    {
        for (int i = 0; i < _rows.Count; i++)
        {
            bool on = i < top.Count;
            _rows[i][0].Text = on ? (top[i].Name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? top[i].Name[..^4] : top[i].Name) : "";
            _rows[i][1].Text = on ? $"{top[i].Cpu * 100:0.0} %" : "";
            _rows[i][2].Text = on ? HardwareInfo.Bytes(top[i].Memory) : "";
        }
    }

    private void Relayout(bool narrow)
    {
        if (_narrow == narrow) return;
        _narrow = narrow;
        Tiles.ColumnDefinitions[1].Width = narrow ? new GridLength(0) : new GridLength(1, GridUnitType.Star);
        Tiles.ColumnSpacing = narrow ? 0 : 8;
        var all = new FrameworkElement[] { CpuTile, GpuTile, MemTile, PingTile, NetTile };
        for (int i = 0; i < all.Length; i++)
        {
            Grid.SetRow(all[i], narrow ? i : i / 2);
            Grid.SetColumn(all[i], narrow ? 0 : i % 2);
        }
        Grid.SetColumnSpan(NetTile, narrow ? 1 : 2);
    }
}
