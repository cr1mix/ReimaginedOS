// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class AnticheatPage : Page
{
    private bool _checking;
    private bool? _bitLocker;

    public AnticheatPage() { InitializeComponent(); }

    protected override async void OnNavigatedTo(NavigationEventArgs e) => await CheckAsync();

    private async Task CheckAsync()
    {
        if (_checking) return;
        _checking = true;
        Busy.IsActive = true; Busy.Visibility = Visibility.Visible; SummaryIcon.Visibility = Visibility.Collapsed;
        RecheckButton.IsEnabled = false;
        Summary.Text = "Checking…";
        SummarySub.Text = "";
        try
        {
            var p = await SystemProbe.RunAsync();
            if (p is not { } probe)
            {
                ShowSummary(CheckState.Unknown, "The system state could not be read", "The Log page has the details.");
                return;
            }

            var checks = AnticheatService.Evaluate(probe)
                .OrderBy(c => c.State switch { CheckState.Fail => 0, CheckState.Warn => 1, CheckState.Unknown => 2, CheckState.Info => 3, _ => 4 }).ToList();
            List.ItemsSource = checks;
            var eac = EacService.Evaluate(probe, await Task.Run(EacService.ReadFirmwareMode));
            EacList.ItemsSource = eac;
            EacMessages.ItemsSource = EacService.Messages(probe, eac);
            _bitLocker = probe.Bool("bitlocker");
            int fails = checks.Count(c => c.State == CheckState.Fail), warns = checks.Count(c => c.State == CheckState.Warn);
            var admin = Elevation.IsAdmin ? "" : " Some checks need administrator rights, so they may show as unknown.";
            if (fails > 0)
                ShowSummary(CheckState.Fail, fails == 1 ? "1 setting blocks kernel anticheats" : $"{fails} settings block kernel anticheats",
                    "Anticheats refuse to start or crash with " + (fails == 1 ? "it. " : "these. ") + FixAdvice(checks) + admin);
            else if (warns > 0)
                ShowSummary(CheckState.Warn, warns == 1 ? "Nothing blocks anticheats, 1 warning" : $"Nothing blocks anticheats, {warns} warnings",
                    "Some games may still complain. Each warning says what it affects." + admin);
            else
                ShowSummary(CheckState.Pass, "Ready for kernel anticheats", "Nothing that anticheats check for is turned off." + admin);
        }
        finally
        {
            _checking = false;
            RecheckButton.IsEnabled = true;
        }
    }

    private static readonly string[] FirmwareChecks = { "Secure Boot", "UEFI boot", "TPM 2.0" };

    private static string FixAdvice(System.Collections.Generic.List<CheckResult> checks)
    {
        var failing = checks.Where(c => c.State == CheckState.Fail).Select(c => c.Name).ToList();
        var parts = new System.Collections.Generic.List<string>();
        if (failing.Any(n => !FirmwareChecks.Contains(n) && n != "Known vulnerable drivers loaded"))
            parts.Add("Restore boot and kernel protection below fixes the Windows settings.");
        var firmware = failing.Where(n => FirmwareChecks.Contains(n)).ToList();
        if (firmware.Count > 0)
        {
            var names = firmware.Count == 1 ? firmware[0] : string.Join(", ", firmware.Take(firmware.Count - 1)) + " and " + firmware[^1];
            parts.Add($"{names} {(firmware.Count == 1 ? "is" : "are")} changed in the firmware (UEFI setup), not in Windows. The Turn on Secure Boot link below shows how.");
        }
        if (failing.Contains("Known vulnerable drivers loaded"))
            parts.Add("Close the tool that loaded the blocked driver.");
        return string.Join(" ", parts);
    }

    private void ShowSummary(CheckState state, string title, string detail)
    {
        Busy.IsActive = false; Busy.Visibility = Visibility.Collapsed;
        SummaryIcon.Glyph = state switch { CheckState.Pass => "", CheckState.Warn => "", CheckState.Fail => "", _ => "" };
        SummaryIcon.Style = Ui.CheckIcon(state);
        SummaryIcon.FontSize = 24;
        SummaryIcon.Visibility = Visibility.Visible;
        Summary.Text = title;
        SummarySub.Text = detail;
    }

    private async void Recheck_Click(object sender, RoutedEventArgs e) => await CheckAsync();
    private void CoreIsolation_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl("windowsdefender://coreisolation");
    private void SecureBootHelp_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl("https://help.ea.com/en/articles/technical-issues/secure-boot/");

    private void EpicHelp_Click(object sender, RoutedEventArgs e) => ScriptRunner.OpenUrl("https://www.epicgames.com/help/c-34254770/c-38015632/why-am-i-getting-a-secure-boot-validation-error-when-i-try-to-participate-in-a-fortnite-tournament-a17540496");

    private async void Uefi_Click(object sender, RoutedEventArgs e)
    {
        var action = Catalog.All.FirstOrDefault(t => t.Id == "Extras/Restart-To-UEFI")?.Actions.FirstOrDefault();
        if (action == null) return;
        UefiButton.IsEnabled = false;
        try { await TweakActions.RunActionAsync(action); }
        finally { UefiButton.IsEnabled = true; }
    }

    private async void Fix_Click(object sender, RoutedEventArgs e)
    {
        if (!ScriptRunner.CanApply)
        {
            App.Window?.ShowNotice("Read-only", "Changes need administrator rights. Use Restart as administrator at the top of the window.", InfoBarSeverity.Warning);
            return;
        }
        var ok = await TweakActions.ConfirmAsync("Restore boot and kernel protection?",
            "These go back to the Windows defaults:\n\n" +
            "Boot configuration: integrity services, test signing, integrity checks, kernel and boot debugging, and early-launch antimalware drivers.\n\n" +
            "DEP from AlwaysOff to OptIn, and the hypervisor from Off to Auto.\n\n" +
            "The VBS opt-out, LSA protection, SEHOP and object manager protection overrides.\n\n" +
            "System-wide exploit protection (CFG, ASLR and SEHOP).\n\n" +
            "Overrides that keep Memory integrity and the IOMMU off, and the early-launch driver WdBoot if its Microsoft file is still there.\n\n" +
            "Tuning tools from the playbook with blocked drivers (RyzenAdj, ThrottleStop, the sensor library) are removed.\n\n" +
            "Defender and Secure Boot are not touched. A backup goes to C:\\ReimaginedOS-ServiceBackup\\kernel-protection. Restart the PC afterwards.\n\n" +
            (_bitLocker == false ? "" : (_bitLocker == true ? "BitLocker is on" : "If BitLocker or device encryption is on") + ": Windows can ask for the recovery key after this change. Have it ready before you continue (account.microsoft.com/devices/recoverykey).") +
            (AppSettings.Current.SimulationMode ? "\n\nSimulation mode is on: nothing will change." : ""),
            "Restore");
        if (!ok) return;
        FixButton.IsEnabled = false;
        try
        {
            var r = await ScriptRunner.ApplyScriptAsync(Pack.KernelProtectionScript, "Force -BitLockerOk", "", "Restore boot and kernel protection");
            if (r.Simulated)
                App.Window?.ShowNotice("Simulated", "Nothing was changed. The Log page shows what would have run.", InfoBarSeverity.Informational);
            else if (r.Ok)
                App.Window?.ShowNotice("Boot and kernel protection restored", "Restart the PC, then check again.", InfoBarSeverity.Success);
            else
                App.Window?.ShowNotice("Restore did not finish", $"The script ended with exit code {r.ExitCode}. The Log page has its output.", InfoBarSeverity.Error);
        }
        finally { FixButton.IsEnabled = true; }
        await CheckAsync();
    }
}
