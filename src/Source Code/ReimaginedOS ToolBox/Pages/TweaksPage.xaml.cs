// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Navigation;
using ReimaginedOS.ToolBox.Controls;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Pages;

public sealed partial class TweaksPage : Page
{
    private List<TweakItem> _items = new();
    private Category? _cat;
    private TweaksQuery? _query;
    private bool _crossSection;

    public TweaksPage() { InitializeComponent(); }

    protected override async void OnNavigatedTo(NavigationEventArgs e)
    {
        _query = e.Parameter as TweaksQuery;
        var q = _query;
        if (q?.CategoryKey != null)
        {
            _cat = Catalog.Categories.FirstOrDefault(c => c.Key == q.CategoryKey);
            _items = _cat?.Items ?? new();
            Header.Text = _cat?.Name ?? "Tweaks";
        }
        else if (q?.ChangedOnly == true)
        {
            _cat = null;
            _crossSection = true;
            Header.Text = "Changed from Windows default";
            OnlyChanged.Visibility = Visibility.Collapsed;
        }
        else
        {
            _cat = null;
            _crossSection = true;
            var s = (q?.Search ?? "").Trim();
            Header.Text = $"Results for “{s}”";
            _items = Catalog.All.Select(t => (t, r: t.SearchRank(s))).Where(x => x.r != null)
                                .OrderBy(x => x.r).ThenBy(x => x.t.Title, StringComparer.CurrentCultureIgnoreCase)
                                .Select(x => x.t).ToList();
        }
        if (q?.ChangedOnly == true) _items = Catalog.All.Where(t => t.IsChanged).ToList();
        var hasToggles = q?.ChangedOnly == true || _items.Any(t => t.IsToggle);
        RefreshButton.Visibility = hasToggles ? Visibility.Visible : Visibility.Collapsed;
        if (q?.ChangedOnly != true) OnlyChanged.Visibility = hasToggles ? Visibility.Visible : Visibility.Collapsed;
        if (_crossSection) List.ElementPrepared += List_ElementPrepared;
        UpdateSummary();
        Show();

        await StatusService.EnsureAsync(_items);
        if (q?.ChangedOnly == true)
        {
            _items = Catalog.All.Where(t => t.IsChanged).ToList();
            Show();
        }
        UpdateSummary();
        if (OnlyChanged.IsChecked == true) Show();
        if (q?.FocusId != null) BringIntoView(q.FocusId);
    }

    private void UpdateSummary()
    {
        if (_cat != null) SubHeader.Text = _cat.StateSummary;
        else if (_query?.ChangedOnly == true)
            SubHeader.Text = _items.Count == 0
                ? "Nothing is changed from Windows default, or the current state is still being read."
                : $"{_items.Count} toggle{(_items.Count == 1 ? "" : "s")} across every section. Turning one back to its Windows default side undoes it.";
        else SubHeader.Text = _items.Count == 1 ? "1 tweak" : $"{_items.Count} tweaks";
        SubHeader.Visibility = string.IsNullOrEmpty(SubHeader.Text) ? Visibility.Collapsed : Visibility.Visible;
    }

    private void Show()
    {
        var view = OnlyChanged.IsChecked == true ? _items.Where(i => i.IsChanged).ToList() : _items;
        List.ItemsSource = view;
        if (view.Count == 0)
        {
            EmptyText.Text = OnlyChanged.IsChecked == true ? "Every toggle on this page is at its Windows default (or its default side is not known)."
                           : _query?.ChangedOnly == true ? ""
                           : _cat == null ? "No tweak matches. Try a shorter word, or a word from what the tweak does."
                           : "This section is empty.";
            EmptyText.Visibility = EmptyText.Text.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
        }
        else EmptyText.Visibility = Visibility.Collapsed;
    }

    private void List_ElementPrepared(ItemsRepeater sender, ItemsRepeaterElementPreparedEventArgs args)
    {
        if (args.Element is TweakCard card) card.ShowCategory = true;
    }

    private void BringIntoView(string id)
    {
        var index = (List.ItemsSource as List<TweakItem>)?.FindIndex(t => t.Id == id) ?? -1;
        if (index < 0) return;
        List.UpdateLayout();
        if (List.GetOrCreateElement(index) is TweakCard card)
        {
            card.UpdateLayout();
            card.StartBringIntoView(new BringIntoViewOptions { VerticalAlignmentRatio = 0.2, AnimationDesired = false });
            card.FocusControl();
        }
    }

    private void Filter_Click(object sender, RoutedEventArgs e) => Show();

    private void Card_StateChanged(object? sender, EventArgs e) => UpdateSummary();

    private async void Refresh_Click(object sender, RoutedEventArgs e)
    {
        RefreshButton.IsEnabled = false;
        var reading = StatusService.RefreshAsync(_items, reuseInFlight: false);
        UpdateSummary();
        try { await reading; }
        finally { RefreshButton.IsEnabled = true; }
        UpdateSummary();
        if (OnlyChanged.IsChecked == true) Show();
    }
}
