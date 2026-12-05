// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox;

public partial class App : Application
{
    public static MainWindow? Window { get; private set; }

    public static bool ArgSimulate { get; private set; }
    public static bool ArgNoElevate { get; private set; }
    public static string? ArgPage { get; private set; }
    public static bool ArgScreenshot { get; private set; }
    public static DispatcherQueue? UiQueue { get; private set; }

    public static void ParseArgs(string[] argv)
    {
        ArgSimulate = Array.IndexOf(argv, "--simulate") >= 0 || Array.IndexOf(argv, "/simulate") >= 0;
        ArgNoElevate = Array.IndexOf(argv, "--no-elevate") >= 0;
        ArgScreenshot = Array.IndexOf(argv, "--screenshot") >= 0;
        var pi = Array.IndexOf(argv, "--page");
        if (pi >= 0 && pi + 1 < argv.Length) ArgPage = argv[pi + 1];
    }

    public App()
    {
        InitializeComponent();
        UnhandledException += (_, e) =>
        {
            LogService.Error("Unhandled: " + e.Exception);
            e.Handled = true;
        };
    }

    protected override void OnLaunched(LaunchActivatedEventArgs args)
    {
        UiQueue = DispatcherQueue.GetForCurrentThread();
        Window = new MainWindow();
        Window.Activate();
    }
}
