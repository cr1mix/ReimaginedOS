// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Runtime.InteropServices;
using Microsoft.UI.Windowing;
using Windows.Graphics;

namespace ReimaginedOS.ToolBox.Services;

public static class WindowPlacement
{
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(IntPtr hwnd);

    private const int BaseW = 1240, BaseH = 820, MinW = 640, MinH = 500;

    public static void Restore(AppWindow w, IntPtr hwnd)
    {
        double scale = Math.Max(1.0, GetDpiForWindow(hwnd) / 96.0);
        if (w.Presenter is OverlappedPresenter op)
        {
            var wa = DisplayArea.GetFromWindowId(w.Id, DisplayAreaFallback.Primary).WorkArea;
            op.PreferredMinimumWidth = Math.Min((int)(MinW * scale), wa.Width);
            op.PreferredMinimumHeight = Math.Min((int)(MinH * scale), wa.Height);
        }

        var s = AppSettings.Current;
        if (s.WindowW > 0 && s.WindowH > 0)
        {
            var saved = new RectInt32(s.WindowX, s.WindowY, s.WindowW, s.WindowH);
            var area = DisplayArea.GetFromRect(saved, DisplayAreaFallback.None);
            if (area != null)
            {
                w.MoveAndResize(saved);
                if (s.WindowMaximized && w.Presenter is OverlappedPresenter p) p.Maximize();
                return;
            }
        }

        var work = DisplayArea.GetFromWindowId(w.Id, DisplayAreaFallback.Primary).WorkArea;
        int width = Math.Min((int)(BaseW * scale), (int)(work.Width * 0.92));
        int height = Math.Min((int)(BaseH * scale), (int)(work.Height * 0.92));
        w.MoveAndResize(new RectInt32(work.X + (work.Width - width) / 2, work.Y + (work.Height - height) / 2, width, height));
    }

    public static void Save(AppWindow w)
    {
        var s = AppSettings.Current;
        if (w.Presenter is OverlappedPresenter p)
        {
            s.WindowMaximized = p.State == OverlappedPresenterState.Maximized;
            if (p.State != OverlappedPresenterState.Restored) { AppSettings.Save(); return; }
        }
        s.WindowX = w.Position.X; s.WindowY = w.Position.Y;
        s.WindowW = w.Size.Width; s.WindowH = w.Size.Height;
        AppSettings.Save();
    }
}
