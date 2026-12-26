// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class RecoveryPage : Page
{
    public RecoveryPage() { InitializeComponent(); }

    protected override void OnNavigatedTo(NavigationEventArgs e) => Load();

    private void Load()
    {
        ShowRepairs();
        ShowAutotune();

        var rb = TuningReport.ReadUndervoltRollback();
        RollbackBar.Message = rb ?? "";
        RollbackBar.IsOpen = rb != null;

        BackupList.Children.Clear();
        foreach (var b in TuningReport.Backups().OrderByDescending(b => b.Exists))
        {
            var card = new SettingsCard
            {
                Header = b.Name,
                Description = b.Detail + "\n" + b.Path,
                IsDescriptionSelectable = true,
                Content = new TextBlock
                {
                    Text = b.StateText,
                    Style = Ui.Style(b.Exists ? "SecondaryText" : "TertiaryCaption"),
                    TextWrapping = TextWrapping.NoWrap,
                },
            };
            BackupList.Children.Add(card);
        }
        OpenBackupsLink.Visibility = Directory.Exists(Paths.ServiceBackup) || Directory.Exists(TuningReport.DataDir) ? Visibility.Visible : Visibility.Collapsed;
    }

    private void ShowRepairs()
    {
        foreach (var card in RepairCards.Children.OfType<SettingsCard>())
        {
            if (card.Content is not Button { Tag: string id } b) continue;
            bool available = Find(id) != null;
            bool hasBackup = id != "Extras/Restore-Default-Services" || File.Exists(Path.Combine(Paths.ServiceBackup, "windows-default-services.reg"));
            b.IsEnabled = available && hasBackup && !ScriptRunner.IsApplying;
            ToolTipService.SetToolTip(b, !available ? "Not available: the ReimaginedOS script pack was not found on this PC."
                : !hasBackup ? "Not available: no service backup was saved on this PC." : null);
        }
    }

    private void ShowAutotune()
    {
        AutotuneRows.Children.Clear();
        AutotuneRows.RowDefinitions.Clear();
        DecisionList.Children.Clear();

        var at = TuningReport.ReadAutotune();
        if (at == null)
        {
            AutotuneState.Text = "Not run on this PC";
            AutotuneSub.Text = "Auto-tune is an optional, experimental playbook page. It measures temperatures and the clock, sets a power policy for the processor, and undoes its own changes if turbo is lost or temperatures climb.";
            AutotuneSub.TextWrapping = TextWrapping.Wrap;
            AutotuneRows.Visibility = Visibility.Collapsed;
            DecisionsPanel.Visibility = Visibility.Collapsed;
            ReportButton.Visibility = Visibility.Collapsed;
            return;
        }

        (AutotuneState.Text, AutotuneSub.Text) = at.RolledBack switch
        {
            "thermal-load" => ("Rolled back", "It ran, then undid every power change because the processor ran too hot under load with them."),
            "clock-lost-turbo" => ("Rolled back", "It ran, then undid every power change because the processor lost its turbo clock."),
            "clock-slower" => ("Rolled back", "It ran, then undid every power change because the processor got slower."),
            "clock-unknown" => ("Rolled back", "It ran, then undid every power change because the clock could not be measured afterwards."),
            "idle-min-state" => ("Partly rolled back", "It ran; the minimum processor state was put back because idle temperatures climbed too far."),
            _ when at.ClockVerdict is "no-turbo-before" => ("Nothing changed", "The processor had no turbo before tuning either. That is probably a BIOS setting, a power limit or cooling."),
            _ when at.ClockVerdict is "lost-turbo" => ("Repaired", "Turbo was gone before auto-tune started, so it put the earlier power plan back."),
            _ when at.ClockVerdict is "unknown" => ("Nothing changed", "The processor clock could not be measured, so no power setting was changed."),
            _ => ("Verified", "It ran, and the clock and temperature checks passed."),
        };
        AutotuneSub.TextWrapping = TextWrapping.Wrap;
        AutotuneRows.Visibility = Visibility.Visible;
        FillRows(AutotuneRows, at.Rows);
        foreach (var d in at.Decisions)
            DecisionList.Children.Add(new TextBlock { Text = d, Style = Ui.Style("SecondaryText"), IsTextSelectionEnabled = true });
        DecisionsPanel.Visibility = at.Decisions.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        ReportButton.Visibility = File.Exists(TuningReport.ReportText) || File.Exists(TuningReport.HardwareJson) ? Visibility.Visible : Visibility.Collapsed;
    }

    private static void FillRows(Grid grid, System.Collections.Generic.IEnumerable<Models.InfoRow> rows)
    {
        grid.Children.Clear();
        grid.RowDefinitions.Clear();
        foreach (var row in rows)
        {
            grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            int r = grid.RowDefinitions.Count - 1;
            var key = new TextBlock { Text = row.Label, Style = Ui.Style("SecondaryText") };
            var val = new TextBlock { Text = row.Value, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true };
            Grid.SetRow(key, r);
            Grid.SetRow(val, r); Grid.SetColumn(val, 1);
            grid.Children.Add(key);
            grid.Children.Add(val);
        }
    }

    private async void Clock_Click(object sender, RoutedEventArgs e)
    {
        ClockButton.IsEnabled = false;
        ClockIcon.Visibility = Visibility.Collapsed; ClockBusy.IsActive = true;
        ClockState.Text = "Measuring…";
        try
        {
            var c = await ClockService.MeasureAsync();
            ClockState.Text = c.Title;
            ClockSub.Text = c.Detail;
            ClockIcon.Style = Ui.CheckIcon(c.State);
            FillRows(ClockRows, c.Rows);
            ClockRows.Visibility = c.Rows.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        }
        finally
        {
            ClockBusy.IsActive = false; ClockIcon.Visibility = Visibility.Visible;
            ClockButton.Content = "Measure again"; ClockButton.IsEnabled = true;
        }
    }

    private static Models.ActionItem? Find(string id) =>
        Catalog.All.FirstOrDefault(t => t.Id.Equals(id, StringComparison.OrdinalIgnoreCase))?.Actions.FirstOrDefault();

    private async void RunAction_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: string id } b) return;
        var action = Find(id);
        if (action == null)
        {
            App.Window?.ShowNotice("Not available", "That repair is not included in this ToolBox's script pack.", InfoBarSeverity.Warning);
            return;
        }
        b.IsEnabled = false;
        try { await TweakActions.RunActionAsync(action); }
        finally { b.IsEnabled = true; }
        Load();
    }

    private void OpenReport_Click(object sender, RoutedEventArgs e) =>
        ScriptRunner.OpenUrl(File.Exists(TuningReport.ReportText) ? TuningReport.ReportText : TuningReport.HardwareJson);

    private void OpenBackups_Click(object sender, RoutedEventArgs e) =>
        ScriptRunner.OpenFolder(Directory.Exists(Paths.ServiceBackup) ? Paths.ServiceBackup : TuningReport.DataDir);
}
