// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class ChangesPage : Page
{
    private bool _busy;

    public ChangesPage() { InitializeComponent(); }

    protected override async void OnNavigatedTo(NavigationEventArgs e) => await LoadAsync(false);

    private async Task LoadAsync(bool reread)
    {
        SetBusy(true);
        EmptyText.Text = "Reading the current state…";
        try
        {
            if (reread) await StatusService.RefreshAsync(Catalog.All, reuseInFlight: false);
            await Baseline.EnsureAsync();
            Show();
        }
        finally { SetBusy(false); }
    }

    private void Show()
    {
        var b = Baseline.Current;
        if (b == null)
        {
            List.ItemsSource = null;
            Info.Text = "";
            EmptyText.Text = AppSettings.Current.SimulationMode ? "Nothing is recorded in simulation mode." : "Nothing is recorded yet. Start the ToolBox as administrator once, then it can compare.";
            EmptyText.Visibility = Visibility.Visible;
            return;
        }
        var now = Baseline.WindowsBuild;
        Info.Text = $"Recorded {b.Recorded:yyyy-MM-dd HH:mm} on Windows build {b.Build}. " + (now == b.Build ? "Windows has not been updated since." : $"Windows is now build {now}.")
                    + (Elevation.IsAdmin ? "" : " Some switches can only be read as administrator and may be wrong here.");
        var list = Baseline.Changes();
        List.ItemsSource = list;
        EmptyText.Text = $"All {b.Toggles.Count} recorded switches are still the same.";
        EmptyText.Visibility = list.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        UpdateButtons();
    }

    private List<Change> Selected => List.SelectedItems.OfType<Change>().ToList();

    private void SetBusy(bool busy)
    {
        _busy = busy;
        Busy.IsActive = busy;
        List.IsEnabled = RefreshButton.IsEnabled = !busy;
        UpdateButtons();
    }

    private void UpdateButtons()
    {
        ApplyButton.IsEnabled = KeepButton.IsEnabled = !_busy && List.SelectedItems.Count > 0;
        AllButton.IsEnabled = !_busy && List.Items.Count > 0;
    }

    private void List_SelectionChanged(object sender, SelectionChangedEventArgs e) => UpdateButtons();
    private void All_Click(object sender, RoutedEventArgs e) => List.SelectAll();
    private async void Refresh_Click(object sender, RoutedEventArgs e) => await LoadAsync(true);
    private void Keep_Click(object sender, RoutedEventArgs e) { Baseline.Accept(Selected); Show(); }

    private async void Apply_Click(object sender, RoutedEventArgs e)
    {
        if (!ScriptRunner.CanApply)
        {
            App.Window?.ShowNotice("Read-only", "Changes need administrator rights. Use Restart as administrator at the top of the window.", InfoBarSeverity.Warning);
            return;
        }
        var pick = Selected;
        var risky = pick.Where(c => c.Item.Risk >= Risk.High && c.Item.DefaultIsOn != c.Was).Select(c => c.Title).ToList();
        if (!await TweakActions.ConfirmAsync("Re-apply these switches?", string.Join("\n", pick.Select(c => $"{c.Title}: {(c.Was ? "on" : "off")}"))
                + (risky.Count > 0 ? "\n\nHigh risk: " + string.Join(", ", risky) + "." : ""), "Re-apply")) return;
        SetBusy(true);
        int ok = 0;
        try { foreach (var c in pick) if (await TweakActions.SetToggleAsync(c.Item, c.Was, confirm: false)) ok++; }
        finally { SetBusy(false); }
        App.Window?.ShowNotice(ok == pick.Count ? "Re-applied" : "Partly re-applied", $"{ok} of {pick.Count} switches are back. Some take effect after a restart."
            + (ok == pick.Count ? "" : " The Log page lists what failed."), ok == pick.Count ? InfoBarSeverity.Success : InfoBarSeverity.Warning);
        Show();
    }
}
