// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.ComponentModel;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using ReimaginedOS.ToolBox.Models;
using ReimaginedOS.ToolBox.Services;

namespace ReimaginedOS.ToolBox.Controls;

public sealed partial class TweakCard : UserControl
{
    public static readonly DependencyProperty ItemProperty =
        DependencyProperty.Register(nameof(Item), typeof(TweakItem), typeof(TweakCard), new PropertyMetadata(null, (d, e) => ((TweakCard)d).OnItemChanged(e.OldValue as TweakItem)));

    public TweakItem? Item { get => (TweakItem?)GetValue(ItemProperty); set => SetValue(ItemProperty, value); }

    public static readonly DependencyProperty ShowCategoryProperty =
        DependencyProperty.Register(nameof(ShowCategory), typeof(bool), typeof(TweakCard), new PropertyMetadata(false, (d, _) => ((TweakCard)d).Render()));

    public bool ShowCategory { get => (bool)GetValue(ShowCategoryProperty); set => SetValue(ShowCategoryProperty, value); }

    public event EventHandler? StateChanged;

    private bool _sync, _subscribed, _wrapped;
    private TweakItem? _actionsFor;

    public TweakCard()
    {
        InitializeComponent();
        Loaded += (_, _) => Subscribe(true);
        Unloaded += (_, _) => Subscribe(false);
        SizeChanged += (_, e) => UpdateWrap(e.NewSize.Width);
    }

    public void FocusControl()
    {
        if (Switch.Visibility == Visibility.Visible) Switch.Focus(FocusState.Programmatic);
        else if (ActionsPanel.Children.Count > 0 && ActionsPanel.Children[0] is Control c) c.Focus(FocusState.Programmatic);
    }

    private void OnItemChanged(TweakItem? old)
    {
        if (old != null && _subscribed) old.PropertyChanged -= Item_PropertyChanged;
        _subscribed = false;
        if (IsLoaded) Subscribe(true);
        Render();
    }

    private void Subscribe(bool on)
    {
        var t = Item;
        if (t == null) return;
        if (on && !_subscribed) { t.PropertyChanged += Item_PropertyChanged; _subscribed = true; Render(); }
        else if (!on && _subscribed) { t.PropertyChanged -= Item_PropertyChanged; _subscribed = false; }
    }

    private void Item_PropertyChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (!ReferenceEquals(sender, Item)) return;
        RenderState();
    }

    private void Render()
    {
        var t = Item;
        if (t == null) return;
        CategoryText.Text = t.CategoryName;
        CategoryText.Visibility = ShowCategory ? Visibility.Visible : Visibility.Collapsed;
        TitleText.Text = t.Title;
        DescriptionText.Text = t.Description;
        DescriptionText.Visibility = t.HasDescription ? Visibility.Visible : Visibility.Collapsed;
        SidesText.Text = t.SidesLine;
        SidesText.Visibility = t.HasSides ? Visibility.Visible : Visibility.Collapsed;

        RiskText.Text = t.RiskText;
        RiskText.Visibility = t.ShowRisk ? Visibility.Visible : Visibility.Collapsed;
        if (t.ShowRisk) RiskText.Style = Ui.RiskText(t.Risk);
        RebootText.Text = t.ShowReboot ? (t.ShowRisk ? ". Needs a restart" : "Needs a restart") : "";
        RiskLine.Visibility = t.ShowRisk || t.ShowReboot ? Visibility.Visible : Visibility.Collapsed;

        AnticheatText.Text = t.AnticheatNote;
        AnticheatPanel.Visibility = t.HasAnticheatNote ? Visibility.Visible : Visibility.Collapsed;

        Switch.Visibility = StateLabel.Visibility = t.IsToggle ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(Switch, t.Title);
        BuildActions(t);
        RenderState();
        _wrapped = false;
        UpdateWrap(ActualWidth);
    }

    private void RenderState()
    {
        var t = Item;
        if (t == null) return;
        _sync = true;
        try { if (Switch.IsOn != t.IsOn) Switch.IsOn = t.IsOn; }
        finally { _sync = false; }
        Switch.IsEnabled = t.IsIdle && !t.IsReading && (t.HasStatus || t.ScriptPath == null);
        StateLabel.Text = t.IsOn ? "On" : "Off";
        StateLabel.Opacity = Switch.IsEnabled ? 1 : 0.5;
        Busy.IsActive = t.IsBusy;
        Busy.Visibility = t.IsBusy ? Visibility.Visible : Visibility.Collapsed;
        foreach (var child in ActionsPanel.Children) if (child is Control c) c.IsEnabled = t.IsIdle;

        var status = t.StatusText;
        StatusText.Text = status;
        StatusText.Visibility = status.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
        StatusText.Style = Ui.TweakStatus(t.StatusKind);
        AutomationProperties.SetHelpText(Switch, status);
    }

    private void BuildActions(TweakItem t)
    {
        if (ReferenceEquals(_actionsFor, t)) return;
        _actionsFor = t;
        ActionsPanel.Children.Clear();
        foreach (var a in t.Actions)
        {
            var b = new Button { Content = a.Label, Tag = a };
            if (a.IsLink) ToolTipService.SetToolTip(b, a.Path);
            b.Click += Action_Click;
            ActionsPanel.Children.Add(b);
        }
        ActionsPanel.Visibility = t.HasActions ? Visibility.Visible : Visibility.Collapsed;
    }

    private void UpdateWrap(double width)
    {
        if (width <= 0) return;
        ControlPanel.Measure(new Windows.Foundation.Size(double.PositiveInfinity, double.PositiveInfinity));
        bool wrap = ControlPanel.DesiredSize.Width > Math.Max(160, width * 0.42);
        if (wrap == _wrapped) return;
        _wrapped = wrap;
        Grid.SetRow(ControlPanel, wrap ? 1 : 0);
        Grid.SetColumn(ControlPanel, wrap ? 0 : 1);
        ControlPanel.HorizontalAlignment = wrap ? HorizontalAlignment.Left : HorizontalAlignment.Right;
        ControlPanel.Margin = wrap ? new Thickness(0, 12, 0, 0) : new Thickness(0);
        TextPanel.Margin = new Thickness(0, 0, wrap ? 0 : 24, 0);
    }

    private async void Switch_Toggled(object sender, RoutedEventArgs e)
    {
        if (_sync || Item is not { } t) return;
        if (Switch.IsOn == t.IsOn || t.IsBusy) return;
        try { await TweakActions.SetToggleAsync(t, Switch.IsOn); }
        finally
        {
            if (ReferenceEquals(Item, t)) RenderState();
            StateChanged?.Invoke(this, EventArgs.Empty);
        }
    }

    private async void Action_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: ActionItem a } b) return;
        b.IsEnabled = false;
        try { await TweakActions.RunActionAsync(a); }
        finally
        {
            if (ReferenceEquals(a.Owner, Item)) RenderState();
            else b.IsEnabled = true;
            StateChanged?.Invoke(this, EventArgs.Empty);
        }
    }
}
