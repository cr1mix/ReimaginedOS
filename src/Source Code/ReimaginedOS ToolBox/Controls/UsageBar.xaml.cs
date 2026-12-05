// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace ReimaginedOS.ToolBox.Controls;

public sealed partial class UsageBar : UserControl
{
    private double _value;

    public UsageBar() { InitializeComponent(); }

    public double WarnAt { get; set; } = 0.9;

    public double Value
    {
        get => _value;
        set
        {
            _value = double.IsFinite(value) ? Math.Clamp(value, 0, 1) : 0;
            UsedColumn.Width = new GridLength(_value, GridUnitType.Star);
            FreeColumn.Width = new GridLength(1 - _value, GridUnitType.Star);
            bool warn = _value >= WarnAt;
            Used.Visibility = warn ? Visibility.Collapsed : Visibility.Visible;
            UsedWarn.Visibility = warn ? Visibility.Visible : Visibility.Collapsed;
        }
    }
}
