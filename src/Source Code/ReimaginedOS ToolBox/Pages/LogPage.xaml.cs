// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System.Collections.Specialized;
using System.IO;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;
using Windows.ApplicationModel.DataTransfer;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class LogPage : Page
{
    private ScrollViewer? _scroller;
    private bool _atBottom = true;

    public LogPage()
    {
        InitializeComponent();
        List.Loaded += (_, _) =>
        {
            _scroller = FindScroller(List);
            if (_scroller != null) _scroller.ViewChanged += (_, _) => _atBottom = _scroller.VerticalOffset >= _scroller.ScrollableHeight - 24;
            ScrollToEnd();
        };
    }

    protected override void OnNavigatedTo(NavigationEventArgs e)
    {
        List.ItemsSource = LogService.Entries;
        LogService.Added += OnAdded;
        LogService.Entries.CollectionChanged += OnCollectionChanged;
        UpdateEmpty();
    }

    protected override void OnNavigatedFrom(NavigationEventArgs e)
    {
        LogService.Added -= OnAdded;
        LogService.Entries.CollectionChanged -= OnCollectionChanged;
    }

    private void OnAdded(LogEntry e)
    {
        if (_atBottom) List.ScrollIntoView(e);
    }

    private void OnCollectionChanged(object? sender, NotifyCollectionChangedEventArgs e) => UpdateEmpty();

    private void UpdateEmpty() => EmptyText.Visibility = LogService.Entries.Count == 0 ? Visibility.Visible : Visibility.Collapsed;

    private void ScrollToEnd()
    {
        if (LogService.Entries.Count > 0) List.ScrollIntoView(LogService.Entries[^1]);
        _atBottom = true;
    }

    private static ScrollViewer? FindScroller(DependencyObject root)
    {
        for (int i = 0; i < VisualTreeHelper.GetChildrenCount(root); i++)
        {
            var child = VisualTreeHelper.GetChild(root, i);
            if (child is ScrollViewer sv) return sv;
            if (FindScroller(child) is { } found) return found;
        }
        return null;
    }

    private void Copy_Click(object sender, RoutedEventArgs e)
    {
        var dp = new DataPackage();
        dp.SetText(LogService.Dump());
        Clipboard.SetContent(dp);
        App.Window?.ShowNotice("Copied", "The log is on the clipboard.", InfoBarSeverity.Success);
    }

    private void OpenFile_Click(object sender, RoutedEventArgs e)
    {
        if (File.Exists(LogService.FilePath)) ScriptRunner.OpenUrl(LogService.FilePath);
        else App.Window?.ShowNotice("No log file yet", "The log file is created with the first entry.", InfoBarSeverity.Informational);
    }

    private void Clear_Click(object sender, RoutedEventArgs e) => LogService.Entries.Clear();
}
