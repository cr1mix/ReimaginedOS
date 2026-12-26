// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using ReimaginedOS.ToolBox.Services;
using Windows.Foundation;

namespace ReimaginedOS.ToolBox.Controls;

/// <summary>A figure with the last minute and a half as a graph.</summary>
public sealed partial class MetricTile : UserControl
{
    private List<double?> _values = new();
    private double _top = 1;

    public MetricTile() { InitializeComponent(); }

    public string Title { get => TitleText.Text; set => TitleText.Text = value; }
    public string Glyph { get => Icon.Glyph; set => Icon.Glyph = value; }

    public void Show(string value, string detail, IEnumerable<double?> values, double top)
    {
        ValueText.Text = value;
        DetailText.Text = detail.Length > 0 ? detail : " ";
        ToolTipService.SetToolTip(DetailText, detail.Length > 0 ? detail : null);
        AutomationProperties.SetName(this, $"{Title}: {value}. {detail}");
        _values = values.ToList();
        _top = Math.Max(top, 0.0001);
        Draw();
    }

    private void Plot_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        Plot.Clip = new RectangleGeometry { Rect = new Rect(0, 0, e.NewSize.Width, e.NewSize.Height) };
        Draw();
    }

    private void Draw()
    {
        double w = Plot.ActualWidth, h = Plot.ActualHeight;
        var line = new PointCollection();
        if (w > 0 && h > 0)
        {
            double step = w / (LiveStats.Keep - 1), x0 = w - (_values.Count - 1) * step;
            for (int i = 0; i < _values.Count; i++)
                if (_values[i] is double v) line.Add(new Point(x0 + i * step, h - 2 - Math.Clamp(v / _top, 0, 1) * (h - 4)));
        }
        Line.Points = line;
        var area = new PointCollection();
        if (line.Count > 1)
        {
            area.Add(new Point(line[0].X, h));
            foreach (var p in line) area.Add(p);
            area.Add(new Point(line[^1].X, h));
        }
        Area.Points = area;
    }
}
