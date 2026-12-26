// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Navigation;
using Polyline = Microsoft.UI.Xaml.Shapes.Polyline;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed class GameCard : Observable
{
    private BitmapImage? _icon, _cover;
    public required Game Game { get; init; }
    public required string Detail { get; init; }
    public string Name => Game.Name;
    public string Tip => $"Play {Game.Name} ({Detail})";
    public BitmapImage? Icon { get => _icon; set => Set(ref _icon, value); }
    public BitmapImage? Cover { get => _cover; set => Set(ref _cover, value); }
}

public sealed partial class GamesPage : Page
{
    private static readonly string[] RuleNames = { "Leave alone", "Slow down", "Close, then reopen" };

    public GamesPage() { InitializeComponent(); }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        GameSession.Changed += OnSession;
        LiveStats.Updated += OnLive;
        OnSession();
        await LoadAsync();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e) { GameSession.Changed -= OnSession; LiveStats.Updated -= OnLive; }

    private async Task LoadAsync()
    {
        ShowAppsSummary();
        var games = await Task.Run(GameLibrary.Find);
        var cards = games.Select(g =>
        {
            var played = GameStore.Current.PlayedFor(g.Id);
            return new GameCard { Game = g, Detail = played.TotalMinutes >= 1 ? $"{g.Store}, {GameSession.Duration(played)} here" : g.Store };
        }).ToList();
        GameGrid.ItemsSource = cards;
        CountText.Text = games.Count == 0 ? "Your games" : $"Your games ({games.Count})";
        EmptyText.Text = "No game was found from Steam, Epic, GOG, Riot, Ubisoft or Roblox. Use Add a game to pick one yourself.";
        EmptyText.Visibility = games.Count == 0 ? Visibility.Visible : Visibility.Collapsed;
        foreach (var c in cards) await PictureAsync(c);
    }

    private static async Task PictureAsync(GameCard c)
    {
        try
        {
            if (c.Game.Cover != null) { c.Cover = new BitmapImage(new Uri(c.Game.Cover)) { DecodePixelWidth = 296 }; return; }
            if (c.Game.IconFile == null || !File.Exists(c.Game.IconFile)) return;
            var file = await Windows.Storage.StorageFile.GetFileFromPathAsync(c.Game.IconFile);
            using var t = await file.GetThumbnailAsync(Windows.Storage.FileProperties.ThumbnailMode.SingleItem, 128);
            if (t == null) return;
            var b = new BitmapImage();
            await b.SetSourceAsync(t);
            c.Icon = b;
        }
        catch { }
    }

    // ---- playing

    private void Game_Click(object sender, ItemClickEventArgs e)
    {
        if (e.ClickedItem is not GameCard c) return;
        if (GameSession.State != GameSession.Phase.Idle) { App.Window?.ShowNotice("A session is already running", $"End the one for {GameSession.Current?.Name} first.", InfoBarSeverity.Informational); return; }
        GameSession.Start(c.Game);
    }

    private async void End_Click(object sender, RoutedEventArgs e) => await GameSession.EndAsync();

    private void OnSession()
    {
        var g = GameSession.Current;
        NowPanel.Visibility = g == null ? Visibility.Collapsed : Visibility.Visible;
        if (g != null)
        {
            NowTitle.Text = GameSession.State == GameSession.Phase.Playing ? "Playing " + g.Name : $"Starting {g.Name}…";
            var (slow, closed) = (GameSession.SlowedApps, GameSession.ClosedApps);
            NowText.Text = AppSettings.Current.SimulationMode ? "Simulation mode: nothing is started or changed."
                : slow + closed == 0 ? "No background app is slowed down. You can pick some under While you play."
                : string.Join(", ", new[] { slow > 0 ? $"{slow} background app{(slow == 1 ? "" : "s")} slowed down" : "", closed > 0 ? $"{closed} closed" : "" }.Where(x => x.Length > 0));
        }
        else NowLive.Text = "";
        ShowSessions();
    }

    private void OnLive(LiveSample s) => DispatcherQueue.TryEnqueue(() =>
    {
        if (GameSession.State != GameSession.Phase.Playing) return;
        var t = GameSession.Played;
        NowLive.Text = $"{(int)t.TotalHours}:{t.Minutes:00}:{t.Seconds:00}   {(GameSession.Fps is int f ? $"{f} FPS   " : "")}Processor {LiveTiles.Percent(s.Cpu)}   Graphics {LiveTiles.Percent(s.Gpu)}{(s.GpuTempC is int c ? $", {c} °C" : "")}{(s.PingMs is int p ? $"   Ping {p} ms" : "")}";
    });

    private void ShowSessions()
    {
        var list = GameStore.Current.Sessions.Take(8).ToList();
        SessionsHeader.Visibility = list.Count == 0 ? Visibility.Collapsed : Visibility.Visible;
        SessionRows.Children.Clear();
        foreach (var s in list)
            SessionRows.Children.Add(new SettingsCard { Glyph = "\uE7FC", Header = $"{s.Game}, {GameSession.Duration(TimeSpan.FromSeconds(s.Seconds))}", Description = Describe(s), Content = FpsFigure(s) });
    }

    public static string Describe(PlayedSession s)
    {
        var text = string.Join(", ", new[]
        {
            s.Fps is int f && GameStore.Current.Before(s) is { Fps: int was } && was > 0 && Math.Abs(f - was) * 100 / was >= 3 ? $"{Math.Abs(f - was)} FPS {(f > was ? "more" : "less")} than last time" : "",
            s.GpuAvg is int g ? $"graphics {g} %" + (s.GpuTempMax is int t ? $" (up to {t} °C)" : "") : "",
            s.CpuAvg is int c ? $"processor {c} %" : "",
            s.MemoryMax is int m ? $"memory up to {m} %" : "",
            s.PingAvg is int p ? $"ping {p} ms (worst {s.PingMax} ms)" : "",
        }.Where(x => x.Length > 0));
        return $"{s.Started:d MMMM, HH:mm}. " + (text.Length > 0 ? char.ToUpper(text[0]) + text[1..] : "");
    }

    private static UIElement? FpsFigure(PlayedSession s)
    {
        if (s.Fps is not int fps) return null;
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 16 };
        if (s.FpsGraph is { Count: > 5 } v)
        {
            const double w = 140, h = 40;
            double top = Math.Max(1, v.Max() * 1.1);
            var line = new Polyline { Width = w, Height = h, Stroke = (Brush)Application.Current.Resources["AccentFillColorDefaultBrush"], StrokeThickness = 1.5, StrokeLineJoin = PenLineJoin.Round, VerticalAlignment = VerticalAlignment.Center };
            for (int i = 0; i < v.Count; i++) line.Points.Add(new Windows.Foundation.Point(i * w / (v.Count - 1), h - 1 - v[i] / top * (h - 2)));
            row.Children.Add(line);
        }
        var text = new StackPanel { VerticalAlignment = VerticalAlignment.Center, MinWidth = 96 };
        text.Children.Add(new TextBlock { Text = $"{fps} FPS", Style = Ui.Style("BodyStrongTextBlockStyle"), HorizontalAlignment = HorizontalAlignment.Right });
        text.Children.Add(new TextBlock { Text = $"1% low {s.FpsLow}", Style = Ui.Style("SecondaryCaption"), HorizontalAlignment = HorizontalAlignment.Right });
        row.Children.Add(text);
        ToolTipService.SetToolTip(row, "Average frames per second while the game was in front. 1% low is the average of the slowest 1% of the frames: a low figure means stutter.");
        return row;
    }

    // ---- games the user adds

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct OpenFile
    {
        public int Size; public IntPtr Owner, Instance; public string Filter; public string? CustomFilter; public int MaxCustom, FilterIndex; public IntPtr File; public int MaxFile;
        public string? FileTitle; public int MaxFileTitle; public string? InitialDir, Title; public int Flags; public short Offset, Extension; public string? DefExt; public IntPtr Data, Hook; public string? Template; public IntPtr R1; public int R2, FlagsEx;
    }
    [DllImport("comdlg32.dll", CharSet = CharSet.Unicode)] private static extern bool GetOpenFileNameW(ref OpenFile o);

    private async void Add_Click(object sender, RoutedEventArgs e)
    {
        if (App.Window == null) return;
        // the classic dialog: the Windows app picker does not open for a program with administrator rights
        var owner = WinRT.Interop.WindowNative.GetWindowHandle(App.Window);
        var buf = Marshal.AllocHGlobal(4096);
        string? path = null;
        try
        {
            Marshal.WriteInt16(buf, 0);
            var o = new OpenFile { Size = Marshal.SizeOf<OpenFile>(), Owner = owner, Filter = "Programs (*.exe)\0*.exe\0\0", File = buf, MaxFile = 2048, Title = "Pick the program of the game", Flags = 0x00001000 | 0x00000800 | 0x00000008 };
            if (GetOpenFileNameW(ref o)) path = Marshal.PtrToStringUni(buf);
        }
        finally { Marshal.FreeHGlobal(buf); }
        if (string.IsNullOrEmpty(path) || !path.EndsWith(".exe", StringComparison.OrdinalIgnoreCase)) return;
        string name = "";
        try { name = System.Diagnostics.FileVersionInfo.GetVersionInfo(path).ProductName?.Trim() ?? ""; } catch { }
        var st = GameStore.Current;
        if (!st.Added.Any(a => a.Exe.Equals(path, StringComparison.OrdinalIgnoreCase))) st.Added.Add(new AddedGame { Exe = path, Name = name.Length is > 1 and < 60 ? name : Path.GetFileNameWithoutExtension(path) });
        st.Save();
        await LoadAsync();
    }

    private async void Refresh_Click(object sender, RoutedEventArgs e) => await LoadAsync();

    // ---- background apps

    private void ShowAppsSummary()
    {
        var rules = GameStore.Current.Rules.Values.ToList();
        int slow = rules.Count(r => r == AppRule.Slow), close = rules.Count(r => r == AppRule.Close);
        AppsText.Text = slow + close == 0 ? "Pick what should slow down or close while you play. OneDrive, Teams and similar slow down unless you change it here."
            : $"You chose {slow} to slow down and {close} to close.";
    }

    private async void Apps_Expanding(Expander sender, ExpanderExpandingEventArgs args)
    {
        AppRows.Children.Clear();
        AppRows.Children.Add(new ProgressRing { IsActive = true, Width = 24, Height = 24, HorizontalAlignment = HorizontalAlignment.Left });
        var apps = await Task.Run(GameSession.RunningApps);
        AppRows.Children.Clear();
        if (apps.Count == 0) AppRows.Children.Add(new TextBlock { Text = "No other app is running.", Style = Ui.Style("SecondaryText") });
        foreach (var a in apps.Take(25))
        {
            var g = new Grid { ColumnSpacing = 16 };
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            g.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            var left = new StackPanel();
            left.Children.Add(new TextBlock { Text = a.Name, TextTrimming = TextTrimming.CharacterEllipsis });
            left.Children.Add(new TextBlock { Text = $"{a.Exe}, {HardwareInfo.Bytes(a.Memory)}", Style = Ui.Style("SecondaryCaption") });
            var box = new ComboBox { ItemsSource = RuleNames, SelectedIndex = (int)GameStore.Current.RuleFor(a.Exe), MinWidth = 180, VerticalAlignment = VerticalAlignment.Center };
            AutomationProperties.SetName(box, a.Name);
            box.SelectionChanged += (_, _) => { if (box.SelectedIndex >= 0) { GameStore.Current.SetRule(a.Exe, (AppRule)box.SelectedIndex); ShowAppsSummary(); } };
            Grid.SetColumn(box, 1);
            g.Children.Add(left);
            g.Children.Add(box);
            AppRows.Children.Add(g);
        }
    }
}
