// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class DiagnosticsPage : Page
{
    private List<DiagnosticsFile> _files = new();

    public DiagnosticsPage() { InitializeComponent(); }

    private async void Collect_Click(object sender, RoutedEventArgs e)
    {
        CollectButton.IsEnabled = SaveButton.IsEnabled = ClockBox.IsEnabled = false;
        Busy.IsActive = true;
        Files.ItemsSource = null;
        Preview.Text = "Collecting…";
        try
        {
            _files = await DiagnosticsService.CollectAsync(ClockBox.IsChecked == true);
            Files.ItemsSource = _files;
            Files.SelectedIndex = 0;
            SaveButton.IsEnabled = _files.Count > 0;
        }
        catch (Exception ex)
        {
            LogService.Error("Diagnostics: " + ex.Message);
            Preview.Text = "The diagnostics could not be collected: " + ex.Message;
        }
        finally { Busy.IsActive = false; CollectButton.IsEnabled = ClockBox.IsEnabled = true; }
    }

    private void Files_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (Files.SelectedItem is DiagnosticsFile f) Preview.Text = f.Text;
    }

    private void Save_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            var zip = DiagnosticsService.Save(_files);
            App.Window?.ShowNotice("Saved", $"{Path.GetFileName(zip)} is on the desktop. Attach it to your message on Discord.", InfoBarSeverity.Success);
        }
        catch (Exception ex)
        {
            LogService.Error("Diagnostics not saved: " + ex.Message);
            App.Window?.ShowNotice("Not saved", ex.Message, InfoBarSeverity.Error);
        }
    }
}
