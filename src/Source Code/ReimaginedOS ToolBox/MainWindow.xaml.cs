// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Linq;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Pages;
using ReimaginedOS.ToolBox.Services;
using Windows.UI;

namespace ReimaginedOS.ToolBox;

public sealed partial class MainWindow : Window
{
    private readonly DispatcherTimer _noticeTimer = new() { Interval = TimeSpan.FromSeconds(8) };
    private static readonly string[] PageTags = { "home", "games", "monitor", "cleanup", "anticheat", "profiles", "changes", "recovery", "diagnostics", "log", "settings" };

    public MainWindow()
    {
        InitializeComponent();
        LogService.Attach(DispatcherQueue);

        SystemBackdrop = new MicaBackdrop();
        ExtendsContentIntoTitleBar = true;
        SetTitleBar(AppTitleBar);
        AppWindow.TitleBar.PreferredHeightOption = TitleBarHeightOption.Tall;
        AppWindow.SetIcon(System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "toolbox.ico"));
        WindowPlacement.Restore(AppWindow, WinRT.Interop.WindowNative.GetWindowHandle(this));
        AppWindow.Closing += AppWindow_Closing;
        if (Content is FrameworkElement root) root.ActualThemeChanged += (_, _) => UpdateCaptionButtons();
        ApplyTheme();

        _noticeTimer.Tick += (_, _) => { Notice.IsOpen = false; _noticeTimer.Stop(); };
        foreach (var bar in new[] { ReadOnlyBar, PackBar, OtherUserBar, Notice })
            bar.RegisterPropertyChangedCallback(InfoBar.IsOpenProperty, (d, _) => ((InfoBar)d).Visibility = ((InfoBar)d).IsOpen ? Visibility.Visible : Visibility.Collapsed);
        UpdateBadges();

        LogService.Info($"ReimaginedOS ToolBox {typeof(App).Assembly.GetName().Version?.ToString(3)} started ({(Elevation.IsAdmin ? "administrator" : "read-only")}{(AppSettings.Current.SimulationMode ? ", simulation mode" : "")})");
        Catalog.Load();
        _ = ShowPackStateAsync();
        BuildCategoryMenu();
        _ = StatusService.WarmUpAsync();
        _ = Baseline.EnsureAsync();
        _ = System.Threading.Tasks.Task.Run(GameSession.RecoverAfterCrash);

        var start = App.ArgPage;
        var cat = start == null ? null : Catalog.Categories.FirstOrDefault(c => c.Key.Equals(start, StringComparison.OrdinalIgnoreCase));
        if (cat != null) NavigateTo("cat:" + cat.Key);
        else if (start != null && PageTags.Contains(start)) NavigateTo(start);
        else NavigateTo("home");

        void firstRender(object? s, object e)
        {
            CompositionTarget.Rendered -= firstRender;
            var ms = (DateTime.Now - System.Diagnostics.Process.GetCurrentProcess().StartTime).TotalMilliseconds;
            LogService.Info($"Window ready {ms:0} ms after process start");
        }
        CompositionTarget.Rendered += firstRender;
    }

    private async System.Threading.Tasks.Task ShowPackStateAsync()
    {
        if (!await Pack.EnsureAsync()) PackBar.IsOpen = true;
    }

    public void ApplyTheme()
    {
        if (Content is FrameworkElement fe)
            fe.RequestedTheme = AppSettings.Current.Theme switch { 1 => ElementTheme.Light, 2 => ElementTheme.Dark, _ => ElementTheme.Default };
        UpdateCaptionButtons();
    }

    private void UpdateCaptionButtons()
    {
        if (Content is not FrameworkElement fe || !AppWindowTitleBar.IsCustomizationSupported()) return;
        bool dark = fe.ActualTheme == ElementTheme.Dark;
        var tb = AppWindow.TitleBar;
        Color fg = dark ? Colors.White : Colors.Black;
        tb.ButtonBackgroundColor = Colors.Transparent;
        tb.ButtonInactiveBackgroundColor = Colors.Transparent;
        tb.ButtonForegroundColor = fg;
        tb.ButtonHoverForegroundColor = fg;
        tb.ButtonPressedForegroundColor = fg;
        tb.ButtonInactiveForegroundColor = dark ? Color.FromArgb(0x5D, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x5C, 0, 0, 0);
        tb.ButtonHoverBackgroundColor = dark ? Color.FromArgb(0x15, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x09, 0, 0, 0);
        tb.ButtonPressedBackgroundColor = dark ? Color.FromArgb(0x0B, 0xFF, 0xFF, 0xFF) : Color.FromArgb(0x06, 0, 0, 0);
    }

    public void UpdateBadges()
    {
        ReadOnlyBar.IsOpen = !Elevation.IsAdmin && !AppSettings.Current.SimulationMode;
        var other = Elevation.OtherSignedInUser;
        if (other != null)
        {
            OtherUserBar.Message = $"The ToolBox runs as '{Environment.UserName}' but '{other}' is signed in. Per-user tweaks (taskbar, Explorer, privacy, mouse) " +
                                   $"would change '{Environment.UserName}', not '{other}'. Sign in with an administrator account to tweak your own profile.";
            OtherUserBar.IsOpen = true;
        }
    }

    private bool _closeConfirmed;

    private async void AppWindow_Closing(AppWindow sender, AppWindowClosingEventArgs args)
    {
        if (ScriptRunner.IsApplying && !_closeConfirmed)
        {
            args.Cancel = true;
            if (await TweakActions.ConfirmAsync("A change is still running",
                    "If you close now it keeps running in the background and you won't see whether it worked.", "Close anyway"))
            {
                _closeConfirmed = true;
                Close();
            }
            return;
        }
        if (GameSession.State != GameSession.Phase.Idle)
        {
            args.Cancel = true;
            if (await TweakActions.ConfirmAsync("A game session is running", "If you close the ToolBox now, the background apps go back to normal and this session gets no more readings. The game keeps running.", "Close anyway"))
            {
                await GameSession.EndAsync();
                Close();
            }
            return;
        }
        WindowPlacement.Save(sender);
    }

    public void BuildCategoryMenu()
    {
        var header = Nav.MenuItems.OfType<NavigationViewItemHeader>().First();
        var idx = Nav.MenuItems.IndexOf(header);
        while (Nav.MenuItems.Count > idx + 1) Nav.MenuItems.RemoveAt(idx + 1);
        var left = Catalog.Categories.ToList();
        foreach (var (name, glyph, sections) in Groups)
        {
            var group = new NavigationViewItem { Content = name, SelectsOnInvoked = false, Icon = new FontIcon { Glyph = glyph } };
            // anything the list above does not name still gets a place: in the last group
            foreach (var c in sections.Length > 0 ? sections.Select(s => left.FirstOrDefault(c => c.Name.Equals(s, StringComparison.OrdinalIgnoreCase))).OfType<Category>().ToList() : left.ToList())
            {
                left.Remove(c);
                group.MenuItems.Add(new NavigationViewItem { Content = c.Name, Tag = "cat:" + c.Key, Icon = new FontIcon { Glyph = c.Glyph } });
            }
            if (group.MenuItems.Count > 0) Nav.MenuItems.Add(group);
        }
    }

    private static readonly (string Name, string Glyph, string[] Sections)[] Groups =
    {
        ("Performance", "\uE945", new[] { "CPU", "GPU", "Gaming", "Network", "Power", "Storage" }),
        ("Look and feel", "\uE790", new[] { "Taskbar", "Explorer", "Windows" }),
        ("Privacy and security", "\uE72E", new[] { "Privacy", "Telemetry", "Security", "Updates" }),
        ("System and apps", "\uE770", new[] { "System", "Services", "Apps" }),
        ("Repair and help", "\uE90F", Array.Empty<string>()),
    };

    private void Select(string tag)
    {
        var parent = Nav.MenuItems.OfType<NavigationViewItem>().FirstOrDefault(g => g.MenuItems.OfType<NavigationViewItem>().Any(i => (string?)i.Tag == tag));
        if (parent != null && Nav.IsPaneOpen) parent.IsExpanded = true;
        Nav.SelectedItem = parent?.MenuItems.OfType<NavigationViewItem>().First(i => (string?)i.Tag == tag)
            ?? Nav.MenuItems.Concat(Nav.FooterMenuItems).OfType<NavigationViewItem>().FirstOrDefault(i => (string?)i.Tag == tag);
    }

    public void ShowNotice(string title, string message, InfoBarSeverity sev)
    {
        Notice.Title = title;
        Notice.Message = message;
        Notice.Severity = sev;
        Notice.IsOpen = true;
        _noticeTimer.Stop();
        if (sev is InfoBarSeverity.Success or InfoBarSeverity.Informational) _noticeTimer.Start();
    }

    public void ShowChanged()
    {
        Nav.SelectedItem = null;
        ContentFrame.Navigate(typeof(TweaksPage), new TweaksQuery(null, null, ChangedOnly: true));
    }

    public void NavigateTo(string tag)
    {
        Select(tag);
        Go(tag);
    }

    private void Go(string tag, string? focusId = null)
    {
        switch (tag)
        {
            case "home": ContentFrame.Navigate(typeof(HomePage)); break;
            case "games": ContentFrame.Navigate(typeof(GamesPage)); break;
            case "monitor": ContentFrame.Navigate(typeof(MonitorPage)); break;
            case "cleanup": ContentFrame.Navigate(typeof(CleanupPage)); break;
            case "anticheat": ContentFrame.Navigate(typeof(AnticheatPage)); break;
            case "profiles": ContentFrame.Navigate(typeof(ProfilesPage)); break;
            case "recovery": ContentFrame.Navigate(typeof(RecoveryPage)); break;
            case "changes": ContentFrame.Navigate(typeof(ChangesPage)); break;
            case "diagnostics": ContentFrame.Navigate(typeof(DiagnosticsPage)); break;
            case "log": ContentFrame.Navigate(typeof(LogPage)); break;
            case "settings": ContentFrame.Navigate(typeof(SettingsPage)); break;
            default:
                if (tag.StartsWith("cat:")) ContentFrame.Navigate(typeof(TweaksPage), new TweaksQuery(tag[4..], null, FocusId: focusId));
                break;
        }
    }

    private void Nav_ItemInvoked(NavigationView sender, NavigationViewItemInvokedEventArgs args)
    {
        if (args.InvokedItemContainer?.Tag is string tag) Go(tag);
    }

    private void Search_TextChanged(AutoSuggestBox sender, AutoSuggestBoxTextChangedEventArgs args)
    {
        if (args.Reason != AutoSuggestionBoxTextChangeReason.UserInput) return;
        var q = sender.Text.Trim();
        sender.ItemsSource = q.Length < 2 ? null : Catalog.All.Select(t => (t, r: t.SearchRank(q))).Where(x => x.r != null)
            .OrderBy(x => x.r).ThenBy(x => x.t.Title, StringComparer.CurrentCultureIgnoreCase).Take(10).Select(x => x.t).ToList();
    }

    private void Search_QuerySubmitted(AutoSuggestBox sender, AutoSuggestBoxQuerySubmittedEventArgs args)
    {
        if (args.ChosenSuggestion is TweakItem t)
        {
            Select("cat:" + t.CategoryKey);
            Go("cat:" + t.CategoryKey, t.Id);
            return;
        }
        var q = args.QueryText.Trim();
        if (q.Length == 0) return;
        Nav.SelectedItem = null;
        ContentFrame.Navigate(typeof(TweaksPage), new TweaksQuery(null, q));
    }

    private void FocusSearch_Invoked(Microsoft.UI.Xaml.Input.KeyboardAccelerator sender, Microsoft.UI.Xaml.Input.KeyboardAcceleratorInvokedEventArgs args)
    {
        args.Handled = true;
        if (!Nav.IsPaneOpen && Nav.DisplayMode != NavigationViewDisplayMode.Expanded) Nav.IsPaneOpen = true;
        Search.Focus(FocusState.Keyboard);
    }

    private void Elevate_Click(object sender, RoutedEventArgs e)
    {
        var args = Environment.GetCommandLineArgs().Skip(1)
            .Where(a => !a.Equals("--no-elevate", StringComparison.OrdinalIgnoreCase) && !a.Equals("--elevated-relaunch", StringComparison.OrdinalIgnoreCase))
            .Append("--elevated-relaunch");
        WindowPlacement.Save(AppWindow);
        Elevation.ReleaseInstance();
        if (Elevation.TryRelaunchElevated(args)) Application.Current.Exit();
        else { Elevation.ClaimInstance(); ShowNotice("Still read-only", "The administrator prompt was declined.", InfoBarSeverity.Warning); }
    }
}

public sealed record TweaksQuery(string? CategoryKey, string? Search, bool ChangedOnly = false, string? FocusId = null);
