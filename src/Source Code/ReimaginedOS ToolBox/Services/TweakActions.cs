// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;
using System.Threading.Tasks;
using Microsoft.UI.Xaml.Controls;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class TweakActions
{
    private static bool _dialogOpen;

    public static async Task<bool> ConfirmAsync(string title, string body, string primary = "Run it")
    {
        if (_dialogOpen || App.Window?.Content is not Microsoft.UI.Xaml.FrameworkElement root || root.XamlRoot == null) return false;
        var dlg = new ContentDialog
        {
            Title = title,
            Content = new ScrollViewer { Content = new TextBlock { Text = body, TextWrapping = Microsoft.UI.Xaml.TextWrapping.Wrap, IsTextSelectionEnabled = true } },
            PrimaryButtonText = primary,
            CloseButtonText = "Cancel",
            DefaultButton = ContentDialogButton.Close,
            XamlRoot = root.XamlRoot,
            RequestedTheme = root.ActualTheme,
            Style = (Microsoft.UI.Xaml.Style)Microsoft.UI.Xaml.Application.Current.Resources["DefaultContentDialogStyle"],
        };
        _dialogOpen = true;
        try { return await dlg.ShowAsync() == ContentDialogResult.Primary; }
        catch (Exception ex) { LogService.Warn("Dialog could not open: " + ex.Message); return false; }
        finally { _dialogOpen = false; }
    }

    private static async Task<bool> GuardAsync(TweakItem t, string what, bool isRevert)
    {
        if (!ScriptRunner.CanApply)
        {
            App.Window?.ShowNotice("Read-only", "Changes need administrator rights. Use Restart as administrator at the top of the window.", InfoBarSeverity.Warning);
            return false;
        }
        if (isRevert || !AppSettings.Current.ConfirmRisky || t.Risk < Risk.High) return true;
        var body = $"{t.Title}: {what}\n\n{t.Description}";
        if (t.HasAnticheatNote) body += "\n\nAnticheat: " + t.AnticheatNote;
        if (t.NeedsReboot) body += "\n\nTakes effect after a restart.";
        if (AppSettings.Current.SimulationMode) body += "\n\nSimulation mode is on: nothing will change.";
        return await ConfirmAsync(t.Risk == Risk.Critical ? "Critical change" : "High-risk change", body);
    }

    public static async Task<bool> SetToggleAsync(TweakItem t, bool on, bool confirm = true)
    {
        if (t.ScriptPath == null) return false;
        var toDefault = t.DefaultIsOn.HasValue && on == t.DefaultIsOn.Value;
        var what = "Turn " + (on ? "on" : "off") + (on ? (t.OnText.Length > 0 ? ": " + t.OnText : "") : (t.OffText.Length > 0 ? ": " + t.OffText : ""));
        if (confirm && !await GuardAsync(t, what, toDefault)) return false;
        if (!confirm && !ScriptRunner.CanApply) return false;
        t.IsBusy = true;
        Baseline.BeforeChange();
        try
        {
            var r = await ScriptRunner.ApplyScriptAsync(t.ScriptPath, t.ParamName, on ? "On" : "Off", $"{t.Title} -> {(on ? "On" : "Off")}");
            if (r.Simulated) { t.IsOn = on; t.Simulated = true; t.Status = on ? "on" : "off"; return true; }
            await StatusService.RefreshAsync(new[] { t }, reuseInFlight: false);
            var said = ScriptText.LastLine(r.Output);
            if (r.Ok && t.HasStatus && t.Status != "unknown" && t.IsOn != on)
                App.Window?.ShowNotice(t.Title, said.Length > 0 ? said : "The setting did not change. The Log page has the script's output.", InfoBarSeverity.Warning);
            else if (t.NeedsReboot && r.Ok) App.Window?.ShowNotice(t.Title, "Done. Restart the PC to finish.", InfoBarSeverity.Informational);
            else if (!r.Ok) App.Window?.ShowNotice(t.Title, Failure(r), InfoBarSeverity.Warning);
            return r.Ok && t.IsOn == on;
        }
        finally { t.IsBusy = false; Baseline.AfterChange(); }
    }

    private static string Failure(RunResult r)
    {
        var said = ScriptText.LastLine(r.Output);
        return (said.Length > 0 ? said + " " : "") + $"(exit code {r.ExitCode}, details on the Log page)";
    }

    /// <summary>One button of a profile the user already confirmed.</summary>
    public static async Task<bool> RunStepAsync(ActionItem a)
    {
        if (!ScriptRunner.CanApply) return false;
        var t = a.Owner!;
        t.IsBusy = true;
        Baseline.BeforeChange();
        try { return (await ScriptRunner.ApplyCmdAsync(a.Path, a.SupportsSilent, $"{t.Title} > {a.Label}")).Ok; }
        finally { t.IsBusy = false; Baseline.AfterChange(); }
    }

    public static async Task RunActionAsync(ActionItem a)
    {
        var t = a.Owner!;
        if (a.IsLink) { ScriptRunner.OpenUrl(a.Path); return; }
        if (!await GuardAsync(t, a.Label, a.IsRevert)) return;
        if (a.IsInteractive) { await Pack.EnsureAsync(); ScriptRunner.OpenInteractive(a.Path, $"{t.Title} > {a.Label}"); return; }

        t.IsBusy = true;
        Baseline.BeforeChange();
        try
        {
            RunResult r;
            var label = $"{t.Title} > {a.Label}";
            if (a.Arg != null) r = await ScriptRunner.ApplyScriptAsync(a.Path, a.ParamName ?? "Mode", a.Arg, label);
            else if (a.Path.EndsWith(".ps1", StringComparison.OrdinalIgnoreCase)) r = await ScriptRunner.ApplyScriptAsync(a.Path, "", null, label);
            else r = await ScriptRunner.ApplyCmdAsync(a.Path, a.SupportsSilent, label);

            if (r.Simulated) { if (a.Arg != null) { t.Status = a.Arg; t.Simulated = true; } return; }
            if (t.Kind == TweakKind.Modes) await StatusService.RefreshAsync(new[] { t }, reuseInFlight: false);
            App.Window?.ShowNotice(label, r.Ok ? (t.NeedsReboot ? "Done. Restart the PC to finish." : "Done.") : Failure(r),
                r.Ok ? InfoBarSeverity.Success : InfoBarSeverity.Warning);
        }
        finally { t.IsBusy = false; Baseline.AfterChange(); }
    }

    public static bool Exists(string? p) => p != null && File.Exists(p);
}
