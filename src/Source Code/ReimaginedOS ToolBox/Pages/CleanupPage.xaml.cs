// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class CleanupPage : Page
{
    private readonly List<(CleanItem Item, CheckBox Box, TextBlock Size, SettingsCard Card)> _rows = new();
    private bool _busy;

    public CleanupPage()
    {
        InitializeComponent();
        foreach (var c in CleanupService.Items())
        {
            var size = new TextBlock { VerticalAlignment = VerticalAlignment.Center, Style = Ui.Style("SecondaryText"), TextWrapping = TextWrapping.NoWrap };
            var box = new CheckBox { IsChecked = c.Recommended, MinWidth = 0 };
            AutomationProperties.SetName(box, c.Title);
            box.Checked += (_, _) => ShowTotal();
            box.Unchecked += (_, _) => ShowTotal();
            var right = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 16 };
            if (c.Folder is string folder)
            {
                var show = new HyperlinkButton { Content = "Show", Padding = new Thickness(8, 4, 8, 4), VerticalAlignment = VerticalAlignment.Center };
                AutomationProperties.SetName(show, "Show " + c.Title);
                show.Click += (_, _) => ScriptRunner.OpenUrl(folder);
                right.Children.Add(show);
            }
            right.Children.Add(size);
            right.Children.Add(box);
            var card = new SettingsCard { Glyph = c.Glyph, Header = c.Title, Description = c.Detail, Content = right };
            Rows.Children.Add(card);
            _rows.Add((c, box, size, card));
        }
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e) => await ScanAsync();

    private List<CleanItem> Picked => _rows.Where(r => r.Box.IsChecked == true && r.Item.Files > 0).Select(r => r.Item).ToList();

    private async Task ScanAsync()
    {
        SetBusy(true);
        Total.Text = "Looking…";
        TotalText.Text = " ";
        try { await CleanupService.MeasureAsync(_rows.Select(r => r.Item).ToList()); }
        finally { SetBusy(false); }
        foreach (var (c, _, size, card) in _rows)
        {
            size.Text = c.Files == 0 ? "Nothing" : HardwareInfo.Bytes(c.Bytes);
            card.Description = c.Detail + (c.Biggest.Length > 0 ? " Biggest: " + c.Biggest + "." : "");
        }
        ShowTotal();
    }

    private void SetBusy(bool on)
    {
        _busy = on;
        Busy.IsActive = on;
        ScanButton.IsEnabled = !on;
        CleanButton.IsEnabled = !on && Picked.Count > 0;
    }

    private void ShowTotal()
    {
        if (_busy) return;
        var p = Picked;
        Total.Text = p.Count == 0 ? "Nothing to clean" : HardwareInfo.Bytes(p.Sum(c => (double)c.Bytes));
        TotalText.Text = p.Count == 0 ? "Tick something below, or come back later." : p.Sum(c => c.Files) == 1 ? "in 1 file can go" : $"in {p.Sum(c => c.Files):N0} files can go";
        CleanButton.IsEnabled = p.Count > 0;
    }

    private async void Scan_Click(object sender, RoutedEventArgs e) => await ScanAsync();

    private async void Clean_Click(object sender, RoutedEventArgs e)
    {
        if (!ScriptRunner.CanApply)
        {
            App.Window?.ShowNotice("Read-only", "Cleaning needs administrator rights. Use Restart as administrator at the top of the window.", InfoBarSeverity.Warning);
            return;
        }
        var pick = Picked;
        if (!await TweakActions.ConfirmAsync("Delete these files?", string.Join("\n", pick.Select(c => $"{c.Title}: {HardwareInfo.Bytes(c.Bytes)}" + (c.Biggest.Length > 0 ? $"\n    Biggest: {c.Biggest}" : ""))) + "\n\nThis can't be undone.", "Delete")) return;
        SetBusy(true);
        long freed;
        try { freed = await CleanupService.CleanAsync(pick); }
        finally { SetBusy(false); }
        App.Window?.ShowNotice("Cleanup", AppSettings.Current.SimulationMode ? "Simulation mode is on: nothing was deleted." : $"{HardwareInfo.Bytes(freed)} freed.", InfoBarSeverity.Success);
        await ScanAsync();
    }
}
