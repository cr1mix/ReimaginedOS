// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Automation.Peers;
using Microsoft.UI.Xaml.Automation.Provider;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Windows.System;

namespace ReimaginedOS.ToolBox.Controls;

public sealed partial class SettingsCard : ContentControl
{
    public static readonly DependencyProperty HeaderProperty = DependencyProperty.Register(nameof(Header), typeof(string), typeof(SettingsCard), new PropertyMetadata("", Changed));
    public static readonly DependencyProperty DescriptionProperty = DependencyProperty.Register(nameof(Description), typeof(string), typeof(SettingsCard), new PropertyMetadata("", Changed));
    public static readonly DependencyProperty GlyphProperty = DependencyProperty.Register(nameof(Glyph), typeof(string), typeof(SettingsCard), new PropertyMetadata("", Changed));
    public static readonly DependencyProperty ActionGlyphProperty = DependencyProperty.Register(nameof(ActionGlyph), typeof(string), typeof(SettingsCard), new PropertyMetadata("", Changed));
    public static readonly DependencyProperty IsClickEnabledProperty = DependencyProperty.Register(nameof(IsClickEnabled), typeof(bool), typeof(SettingsCard), new PropertyMetadata(false, Changed));
    public static readonly DependencyProperty IsDescriptionSelectableProperty = DependencyProperty.Register(nameof(IsDescriptionSelectable), typeof(bool), typeof(SettingsCard), new PropertyMetadata(false));

    public string Header { get => (string)GetValue(HeaderProperty); set => SetValue(HeaderProperty, value); }
    public string Description { get => (string)GetValue(DescriptionProperty); set => SetValue(DescriptionProperty, value); }
    public string Glyph { get => (string)GetValue(GlyphProperty); set => SetValue(GlyphProperty, value); }
    public string ActionGlyph { get => (string)GetValue(ActionGlyphProperty); set => SetValue(ActionGlyphProperty, value); }
    public bool IsClickEnabled { get => (bool)GetValue(IsClickEnabledProperty); set => SetValue(IsClickEnabledProperty, value); }
    public bool IsDescriptionSelectable { get => (bool)GetValue(IsDescriptionSelectableProperty); set => SetValue(IsDescriptionSelectableProperty, value); }

    public event RoutedEventHandler? Click;

    public double WrapThreshold { get; set; } = 476;

    private FrameworkElement? _icon, _desc, _content, _chevron, _text;
    private bool _pressed, _over, _wrapped;

    public SettingsCard()
    {
        SizeChanged += (_, e) => UpdateWrap(e.NewSize.Width);
        IsEnabledChanged += (_, _) => UpdateStates();
    }

    protected override void OnApplyTemplate()
    {
        base.OnApplyTemplate();
        _icon = GetTemplateChild("IconPresenter") as FrameworkElement;
        _desc = GetTemplateChild("DescriptionPresenter") as FrameworkElement;
        _content = GetTemplateChild("ContentPresenter") as FrameworkElement;
        _chevron = GetTemplateChild("ChevronPresenter") as FrameworkElement;
        _text = GetTemplateChild("TextPanel") as FrameworkElement;
        _wrapped = false;
        UpdateParts();
        UpdateWrap(ActualWidth);
        UpdateStates();
    }

    protected override void OnContentChanged(object oldContent, object newContent)
    {
        base.OnContentChanged(oldContent, newContent);
        UpdateParts();
    }

    private static void Changed(DependencyObject d, DependencyPropertyChangedEventArgs e) => ((SettingsCard)d).UpdateParts();

    private void UpdateParts()
    {
        IsTabStop = IsClickEnabled;
        AutomationProperties.SetName(this, Header ?? "");
        if (_icon != null) _icon.Visibility = string.IsNullOrEmpty(Glyph) ? Visibility.Collapsed : Visibility.Visible;
        if (_desc != null) _desc.Visibility = string.IsNullOrEmpty(Description) ? Visibility.Collapsed : Visibility.Visible;
        if (_content != null) _content.Visibility = Content == null ? Visibility.Collapsed : Visibility.Visible;
        if (_chevron != null) _chevron.Visibility = IsClickEnabled && !string.IsNullOrEmpty(ActionGlyph) ? Visibility.Visible : Visibility.Collapsed;
        if (_text != null) _text.Margin = new Thickness(0, 0, Content == null ? 0 : 24, 0);
    }

    private void UpdateWrap(double width)
    {
        if (_content == null || _text == null || width <= 0) return;
        bool wrap = Content != null && width < WrapThreshold;
        if (wrap == _wrapped) return;
        _wrapped = wrap;
        Grid.SetRow(_content, wrap ? 1 : 0);
        Grid.SetColumn(_content, wrap ? 1 : 2);
        _content.HorizontalAlignment = wrap ? HorizontalAlignment.Left : HorizontalAlignment.Right;
        _content.Margin = wrap ? new Thickness(0, 10, 0, 0) : new Thickness(0);
        _text.Margin = new Thickness(0, 0, wrap || Content == null ? 0 : 24, 0);
    }

    private void UpdateStates()
    {
        var state = !IsEnabled ? "Disabled" : !IsClickEnabled ? "Normal" : _pressed ? "Pressed" : _over ? "PointerOver" : "Normal";
        VisualStateManager.GoToState(this, state, true);
    }

    protected override void OnPointerEntered(PointerRoutedEventArgs e) { base.OnPointerEntered(e); _over = true; UpdateStates(); }
    protected override void OnPointerExited(PointerRoutedEventArgs e) { base.OnPointerExited(e); _over = false; _pressed = false; UpdateStates(); }
    protected override void OnPointerCaptureLost(PointerRoutedEventArgs e) { base.OnPointerCaptureLost(e); _pressed = false; UpdateStates(); }

    protected override void OnPointerPressed(PointerRoutedEventArgs e)
    {
        base.OnPointerPressed(e);
        if (!IsClickEnabled || e.Handled || !e.GetCurrentPoint(this).Properties.IsLeftButtonPressed) return;
        _pressed = true;
        CapturePointer(e.Pointer);
        UpdateStates();
        e.Handled = true;
    }

    protected override void OnPointerReleased(PointerRoutedEventArgs e)
    {
        base.OnPointerReleased(e);
        if (!_pressed) return;
        _pressed = false;
        ReleasePointerCapture(e.Pointer);
        var p = e.GetCurrentPoint(this).Position;
        bool inside = p.X >= 0 && p.Y >= 0 && p.X <= ActualWidth && p.Y <= ActualHeight;
        UpdateStates();
        e.Handled = true;
        if (inside) RaiseClick();
    }

    protected override void OnKeyUp(KeyRoutedEventArgs e)
    {
        base.OnKeyUp(e);
        if (IsClickEnabled && !e.Handled && (e.Key == VirtualKey.Enter || e.Key == VirtualKey.Space))
        {
            e.Handled = true;
            RaiseClick();
        }
    }

    private void RaiseClick()
    {
        if (IsClickEnabled && IsEnabled) Click?.Invoke(this, new RoutedEventArgs());
    }

    protected override AutomationPeer OnCreateAutomationPeer() => new CardPeer(this);

    private sealed partial class CardPeer : FrameworkElementAutomationPeer, IInvokeProvider
    {
        private readonly SettingsCard _card;
        public CardPeer(SettingsCard owner) : base(owner) { _card = owner; }
        protected override AutomationControlType GetAutomationControlTypeCore() => _card.IsClickEnabled ? AutomationControlType.Button : AutomationControlType.Group;
        protected override string GetClassNameCore() => nameof(SettingsCard);
        protected override string GetNameCore() { var n = base.GetNameCore(); return string.IsNullOrEmpty(n) ? _card.Header : n; }
        protected override string GetHelpTextCore() { var h = base.GetHelpTextCore(); return string.IsNullOrEmpty(h) ? _card.Description : h; }
        protected override object? GetPatternCore(PatternInterface p) => p == PatternInterface.Invoke && _card.IsClickEnabled ? this : base.GetPatternCore(p);
        public void Invoke() => _card.RaiseClick();
    }
}
