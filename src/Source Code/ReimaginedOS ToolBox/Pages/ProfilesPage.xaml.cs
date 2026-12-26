// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class ProfilesPage : Page
{
    private List<PlanStep> _plan = new();
    private bool _stateReady, _busy, _narrow;

    public ProfilesPage()
    {
        InitializeComponent();
        Layout.SizeChanged += (_, e) => Relayout(e.NewSize.Width);
    }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        Reload();
        if (ProfileList.Items.Count > 0) ProfileList.SelectedIndex = 0;
        await StatusService.EnsureAsync(Catalog.All);
        _stateReady = true;
        ShowPlan(ProfileList.SelectedItem as Profile);
    }

    private void Reload(string? select = null)
    {
        var all = ProfileService.BuiltIns().Concat(ProfileService.Saved()).ToList();
        ProfileList.ItemsSource = all;
        var pick = select == null ? null : all.FirstOrDefault(p => p.FilePath != null && p.FilePath.Equals(select, StringComparison.OrdinalIgnoreCase));
        ProfileList.SelectedItem = pick;
        ShowPlan(pick);
    }

    private void ShowPlan(Profile? p)
    {
        DeleteButton.IsEnabled = p is { BuiltIn: false } && !_busy;
        if (p == null)
        {
            PlanTitle.Text = "Select a profile";
            PlanSub.Text = "You'll see exactly which toggles it would change on this PC. Nothing runs until you select Apply. "
                         + "Built-in profiles only use toggles with a known Windows default.";
            PlanList.ItemsSource = null;
            ApplyButton.IsEnabled = false;
            return;
        }
        PlanTitle.Text = p.Name;
        var about = p.BuiltIn ? p.Description + "\n\n" : "";
        if (!_stateReady)
        {
            PlanSub.Text = about + "Reading the current state…";
            PlanList.ItemsSource = null;
            ApplyButton.IsEnabled = false;
            return;
        }
        _plan = ProfileService.Plan(p);
        var missing = p.Toggles.Keys.Count(k => !Catalog.All.Any(t => t.Id.Equals(k, StringComparison.OrdinalIgnoreCase)));
        var line = _plan.Count switch
        {
            0 => "This PC already matches the profile.",
            1 => "1 change on this PC:",
            _ => $"{_plan.Count} changes on this PC:",
        };
        if (missing > 0)
            line += missing == 1 ? " 1 toggle in the profile isn't in this ToolBox and is skipped."
                                 : $" {missing} toggles in the profile aren't in this ToolBox and are skipped.";
        PlanSub.Text = about + line;
        PlanList.ItemsSource = _plan;
        ApplyButton.IsEnabled = _plan.Count > 0 && !_busy;
    }

    private void ProfileList_SelectionChanged(object sender, SelectionChangedEventArgs e) => ShowPlan(ProfileList.SelectedItem as Profile);

    private void NameBox_KeyDown(object sender, KeyRoutedEventArgs e)
    {
        if (e.Key == Windows.System.VirtualKey.Enter) { e.Handled = true; Save_Click(sender, e); }
    }

    private async void Save_Click(object sender, RoutedEventArgs e)
    {
        var name = NameBox.Text.Trim();
        if (name.Length == 0)
        {
            App.Window?.ShowNotice("Name the profile", "Type a name for the profile, then select Save.", InfoBarSeverity.Informational);
            NameBox.Focus(FocusState.Programmatic);
            return;
        }
        var file = ProfileService.FileFor(name);
        if (File.Exists(file) && !await TweakActions.ConfirmAsync("Replace this profile?",
                $"A profile named '{Path.GetFileNameWithoutExtension(file)}' already exists. Replace it with the current toggles?", "Replace"))
            return;

        SaveButton.IsEnabled = false;
        try
        {
            await StatusService.EnsureAsync(Catalog.All);
            var p = ProfileService.SaveCurrent(name);
            NameBox.Text = "";
            Reload(p.FilePath);
            App.Window?.ShowNotice("Profile saved", $"'{p.Name}' holds {p.Toggles.Count} toggles.", InfoBarSeverity.Success);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or NotSupportedException or ArgumentException)
        {
            LogService.Error("Profile not saved: " + ex.Message);
            App.Window?.ShowNotice("Profile not saved", ex.Message, InfoBarSeverity.Error);
        }
        finally { SaveButton.IsEnabled = true; }
    }

    private void OpenFolder_Click(object sender, RoutedEventArgs e)
    {
        try { Directory.CreateDirectory(Paths.ProfilesFolder); }
        catch (Exception ex) { LogService.Warn(ex.Message); }
        ScriptRunner.OpenFolder(Paths.ProfilesFolder);
    }

    private async void Apply_Click(object sender, RoutedEventArgs e)
    {
        if (!ScriptRunner.CanApply)
        {
            App.Window?.ShowNotice("Read-only", "Changes need administrator rights. Use Restart as administrator at the top of the window.", InfoBarSeverity.Warning);
            return;
        }
        var plan = _plan.ToList();
        var risky = plan.Where(s => s.Item.Risk >= Risk.High && (s.Action != null || s.Item.DefaultIsOn != s.Target)).Select(s => s.Title).ToList();
        var body = (plan.Count == 1 ? "1 change will be made." : $"{plan.Count} changes will be made, one after another.")
                   + " Your current toggles are saved first as a profile, so you can go back."
                   + (risky.Count > 0 ? "\n\nHigh risk: " + string.Join(", ", risky) + "." : "")
                   + (AppSettings.Current.SimulationMode ? "\n\nSimulation mode is on: nothing will change." : "");
        if (!await TweakActions.ConfirmAsync("Apply this profile?", body, "Apply")) return;

        if (!AppSettings.Current.SimulationMode)
        {
            try { ProfileService.SaveCurrent($"Before {PlanTitle.Text} {DateTime.Now:yyyy-MM-dd HHmm}"); }
            catch (Exception ex)
            {
                LogService.Error("Profile not saved: " + ex.Message);
                App.Window?.ShowNotice("Nothing was changed", "The current toggles could not be saved first: " + ex.Message, InfoBarSeverity.Error);
                return;
            }
        }
        SetBusy(true);
        int ok;
        try { ok = await ProfileService.ApplyAsync(plan); }
        finally { SetBusy(false); }
        if (AppSettings.Current.SimulationMode)
            App.Window?.ShowNotice("Simulated", "Nothing was changed. The Log page shows what would have run.", InfoBarSeverity.Informational);
        else
            App.Window?.ShowNotice(ok == plan.Count ? "Profile applied" : "Profile partly applied",
                $"{ok} of {plan.Count} changes done. Some take effect after a restart." + (ok == plan.Count ? "" : " The Log page lists what failed."),
                ok == plan.Count ? InfoBarSeverity.Success : InfoBarSeverity.Warning);
        var keep = (ProfileList.SelectedItem as Profile)?.Name;
        Reload();
        ProfileList.SelectedItem = ProfileList.Items.OfType<Profile>().FirstOrDefault(p => p.Name == keep);
    }

    private void SetBusy(bool busy)
    {
        _busy = busy;
        Busy.IsActive = busy;
        ProfileList.IsEnabled = !busy;
        SaveButton.IsEnabled = !busy;
        ApplyButton.IsEnabled = !busy && _plan.Count > 0;
        DeleteButton.IsEnabled = !busy && ProfileList.SelectedItem is Profile { BuiltIn: false };
    }

    private async void Delete_Click(object sender, RoutedEventArgs e)
    {
        if (ProfileList.SelectedItem is not Profile { BuiltIn: false, FilePath: { } f } p) return;
        if (!await TweakActions.ConfirmAsync("Delete this profile?", $"'{p.Name}' will be deleted from {Paths.ProfilesFolder}.", "Delete")) return;
        try { File.Delete(f); LogService.Info("Profile deleted: " + f); }
        catch (Exception ex) { LogService.Error("Profile not deleted: " + ex.Message); App.Window?.ShowNotice("Profile not deleted", ex.Message, InfoBarSeverity.Error); }
        Reload();
    }

    private void Relayout(double width)
    {
        bool narrow = width < 680;
        if (narrow == _narrow) return;
        _narrow = narrow;
        Layout.ColumnDefinitions[0].Width = narrow ? new GridLength(1, GridUnitType.Star) : new GridLength(320);
        Layout.ColumnDefinitions[1].Width = narrow ? new GridLength(0) : new GridLength(1, GridUnitType.Star);
        Layout.ColumnSpacing = narrow ? 0 : 16;
        Layout.RowDefinitions[3].Height = narrow ? GridLength.Auto : new GridLength(1, GridUnitType.Star);
        Layout.RowDefinitions[4].Height = narrow ? new GridLength(1, GridUnitType.Star) : GridLength.Auto;
        ListCard.MaxHeight = narrow ? 220 : double.PositiveInfinity;
        ListCard.Margin = narrow ? new Thickness(0, 0, 0, 8) : new Thickness(0);
        Grid.SetRow(PlanCard, narrow ? 4 : 3);
        Grid.SetColumn(PlanCard, narrow ? 0 : 1);
    }
}
