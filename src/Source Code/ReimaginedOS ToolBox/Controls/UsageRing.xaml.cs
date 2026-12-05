// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;

namespace ReimaginedOS.ToolBox.Controls;

public sealed partial class UsageRing : UserControl
{
    private double? _value;

    public UsageRing() { InitializeComponent(); Draw(); }

    public double? Value { get => _value; set { _value = value is double v ? Math.Clamp(v, 0, 1) : null; Draw(); } }

    public string Label { get => LabelText.Text; set => LabelText.Text = value; }

    private void Draw()
    {
        double size = Root.Width, t = Track.StrokeThickness, r = (size - t) / 2, c = size / 2;
        ValueText.Text = _value is double v0 ? $"{Math.Round(v0 * 100):0}%" : "–";
        AutomationProperties.SetName(this, (LabelText.Text.Length > 0 ? LabelText.Text + " " : "") + ValueText.Text);
        if (_value is not double v || v <= 0.001) { Arc.Data = null; return; }
        if (v >= 0.999)
        {
            Arc.Data = new EllipseGeometry { Center = new Point(c, c), RadiusX = r, RadiusY = r };
            return;
        }
        double a = v * 2 * Math.PI;
        var start = new Point(c, c - r);
        var end = new Point(c + r * Math.Sin(a), c - r * Math.Cos(a));
        var fig = new PathFigure { StartPoint = start, IsClosed = false, IsFilled = false };
        fig.Segments.Add(new ArcSegment { Point = end, Size = new Size(r, r), IsLargeArc = v > 0.5, SweepDirection = SweepDirection.Clockwise });
        var geo = new PathGeometry();
        geo.Figures.Add(fig);
        Arc.Data = geo;
    }
}
