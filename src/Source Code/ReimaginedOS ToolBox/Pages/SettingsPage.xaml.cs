// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Reflection;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class SettingsPage : Page
{
    private bool _loading;

    public SettingsPage() { InitializeComponent(); }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        _loading = true;
        var s = AppSettings.Current;
        SimSwitch.IsOn = s.SimulationMode;
        SimSwitch.IsEnabled = !App.ArgSimulate;
        if (App.ArgSimulate)
            SimCard.Description += " It is on for this session because the ToolBox was started with --simulate.";
        RpSwitch.IsOn = s.RestorePointBeforeApply;
        ConfirmSwitch.IsOn = s.ConfirmRisky;
        ThemeBox.SelectedIndex = Math.Clamp(s.Theme, 0, 2);
        UpdateLabels();
        var v = Assembly.GetExecutingAssembly().GetName().Version;
        VersionText.Text = $"Version {v?.ToString(3)}";
        AboutText.Text = $"Copyright (C) ReimaginedOS and {Brand.Author}. Free software under the GNU General Public License, version 3 or later.\n" +
                         $"Settings and the log are kept in {AppSettings.Folder}";
        _loading = false;
    }

    private void UpdateLabels()
    {
        SimLabel.Text = SimSwitch.IsOn ? "On" : "Off";
        SimLabel.Opacity = SimSwitch.IsEnabled ? 1 : 0.5;
        RpLabel.Text = RpSwitch.IsOn ? "On" : "Off";
        ConfirmLabel.Text = ConfirmSwitch.IsOn ? "On" : "Off";
    }

    private void Any_Changed(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        UpdateLabels();
        var s = AppSettings.Current;
        s.SimulationMode = SimSwitch.IsOn;
        s.RestorePointBeforeApply = RpSwitch.IsOn;
        s.ConfirmRisky = ConfirmSwitch.IsOn;
        AppSettings.Save();
        App.Window?.UpdateBadges();
        LogService.Info($"Settings: simulation={s.SimulationMode}, restorePoint={s.RestorePointBeforeApply}, confirmRisky={s.ConfirmRisky}");
    }

    private void Theme_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading) return;
        AppSettings.Current.Theme = ThemeBox.SelectedIndex;
        AppSettings.Save();
        App.Window?.ApplyTheme();
    }

    private void Discord_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl(Brand.Discord);
    private void Website_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl(Brand.Website);
    private void GitHub_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl(Brand.GitHub);
}
