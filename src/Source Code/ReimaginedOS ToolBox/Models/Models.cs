// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Linq;
using System.Runtime.CompilerServices;

namespace ReimaginedOS.ToolBox.Models;

public abstract class Observable : INotifyPropertyChanged
{
    public event PropertyChangedEventHandler? PropertyChanged;
    protected bool Set<T>(ref T field, T value, [CallerMemberName] string? name = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value)) return false;
        field = value;
        OnChanged(name);
        return true;
    }
    protected void OnChanged([CallerMemberName] string? name = null)
    {
        var h = PropertyChanged;
        if (h == null) return;
        var dq = App.UiQueue;
        if (dq == null || dq.HasThreadAccess) h(this, new PropertyChangedEventArgs(name));
        else dq.TryEnqueue(() => h(this, new PropertyChangedEventArgs(name)));
    }
}

public enum Risk { Low, Medium, High, Critical }
public enum TweakKind { Toggle, Modes, Actions, Links }
public enum LogLevel { Info, Success, Warning, Error, Output }
public enum CheckState { Pass, Warn, Fail, Info, Unknown }
public enum TweakState { None, Pending, Unknown, Default, Changed, Neutral }

public sealed class ActionItem
{
    public required string Label { get; init; }
    public required string Path { get; init; }
    public string? Arg { get; init; }
    public string? ParamName { get; init; }
    public bool IsLink { get; init; }
    public bool IsInteractive { get; init; }
    public bool SupportsSilent { get; init; }
    public TweakItem? Owner { get; set; }
    public bool IsRevert => Label.Contains("Disable", StringComparison.OrdinalIgnoreCase) && Owner?.Kind == TweakKind.Toggle
                            || Label.Contains("Restore", StringComparison.OrdinalIgnoreCase)
                            || Label.Contains("Default", StringComparison.OrdinalIgnoreCase);
}

public sealed class TweakItem : Observable
{
    internal TweakItem() { }

    public override string ToString() => $"{Title}, {CategoryName}";

    public required string Id { get; init; }
    public required string CategoryKey { get; init; }
    public required string CategoryName { get; init; }
    public required string Title { get; init; }
    public required string Folder { get; init; }
    public TweakKind Kind { get; init; }
    public string? ScriptPath { get; init; }
    public string ParamName { get; init; } = "Mode";
    public List<ActionItem> Actions { get; } = new();

    public string Description { get; set; } = "";
    public Risk Risk { get; set; } = Risk.Low;
    public bool NeedsReboot { get; set; }
    public string AnticheatNote { get; set; } = "";
    public string[] Tags { get; set; } = Array.Empty<string>();

    private bool _isOn;
    public bool IsOn { get => _isOn; set { if (Set(ref _isOn, value)) RaiseStatus(); } }

    private void RaiseStatus()
    {
        foreach (var n in new[] { nameof(StatusText), nameof(StatusKind), nameof(IsChanged) }) OnChanged(n);
    }

    public string OnText { get; set; } = "";
    public string OffText { get; set; } = "";
    public bool? DefaultIsOn { get; set; }
    public bool HasSides => IsToggle && (OnText.Length > 0 || OffText.Length > 0);
    public string SidesLine => string.Join("   ", new[] { OnText.Length > 0 ? "On: " + Sentence(OnText) : "", OffText.Length > 0 ? "Off: " + Sentence(OffText) : "" }.Where(x => x.Length > 0));
    private static string Sentence(string s) { s = s.Trim(); return s.Length == 0 || ".!?)".Contains(s[^1]) ? s : s + "."; }
    public bool IsChanged => IsToggle && DefaultIsOn.HasValue && HasStatus && _status != "unknown" && _isOn != DefaultIsOn.Value;

    private string _status = "";
    public string Status { get => _status; set { if (Set(ref _status, value)) { RaiseStatus(); OnChanged(nameof(HasStatus)); } } }
    public bool HasStatus => !string.IsNullOrEmpty(_status);
    public bool ShowStatus => Kind is TweakKind.Toggle or TweakKind.Modes;

    public TweakState StatusKind => !ShowStatus || ScriptPath == null ? TweakState.None
        : _reading || !HasStatus ? TweakState.Pending
        : _status == "unknown" ? TweakState.Unknown
        : IsChanged ? TweakState.Changed
        : Kind == TweakKind.Toggle && DefaultIsOn.HasValue ? TweakState.Default
        : TweakState.Neutral;

    public string StatusText
    {
        get
        {
            var kind = StatusKind;
            var text = kind switch
            {
                TweakState.Pending => "Reading the current state…",
                TweakState.Unknown => Kind == TweakKind.Modes ? "The current mode could not be read" : "The current state could not be read",
                TweakState.Changed => "Changed from Windows default",
                TweakState.Default => "Windows default",
                TweakState.Neutral => Kind == TweakKind.Modes ? "Current mode: " + _status : "",
                _ => "",
            };
            return _simulated && text.Length > 0 && kind != TweakState.Pending ? text + " (simulated, nothing was changed)" : text;
        }
    }

    private bool _busy;
    public bool IsBusy { get => _busy; set { if (Set(ref _busy, value)) OnChanged(nameof(IsIdle)); } }
    public bool IsIdle => !_busy;

    private bool _reading;
    public bool IsReading { get => _reading; set { if (Set(ref _reading, value)) RaiseStatus(); } }

    private bool _simulated;
    public bool Simulated { get => _simulated; set { if (Set(ref _simulated, value)) RaiseStatus(); } }

    public bool IsToggle => Kind == TweakKind.Toggle;
    public bool HasActions => Actions.Count > 0;
    public bool HasDescription => !string.IsNullOrWhiteSpace(Description);
    public bool HasAnticheatNote => !string.IsNullOrWhiteSpace(AnticheatNote);
    public bool ShowRisk => Risk != Risk.Low;
    public bool ShowReboot => NeedsReboot;
    public string RiskText => Risk switch { Risk.Medium => "Medium risk", Risk.High => "High risk", Risk.Critical => "Critical risk", _ => "" };

    public void Refresh()
    {
        foreach (var n in new[] { nameof(Description), nameof(HasDescription), nameof(ShowRisk), nameof(RiskText), nameof(ShowReboot), nameof(HasAnticheatNote), nameof(AnticheatNote), nameof(StatusText), nameof(StatusKind), nameof(HasSides), nameof(SidesLine) })
            OnChanged(n);
    }

    public int? SearchRank(string query)
    {
        var words = query.Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
        if (words.Length == 0) return null;
        int worst = 0;
        foreach (var w in words)
        {
            int r = Title.StartsWith(w, StringComparison.OrdinalIgnoreCase) || Title.Contains(" " + w, StringComparison.OrdinalIgnoreCase) ? 0
                  : Title.Contains(w, StringComparison.OrdinalIgnoreCase) ? 1
                  : Array.Exists(Tags, t => t.Contains(w, StringComparison.OrdinalIgnoreCase)) ? 2
                  : Description.Contains(w, StringComparison.OrdinalIgnoreCase) || OnText.Contains(w, StringComparison.OrdinalIgnoreCase) || OffText.Contains(w, StringComparison.OrdinalIgnoreCase) ? 3
                  : CategoryName.Contains(w, StringComparison.OrdinalIgnoreCase) ? 4
                  : -1;
            if (r < 0) return null;
            worst = Math.Max(worst, r);
        }
        return worst;
    }

    public bool Matches(string q) => SearchRank(q) != null;
}

public sealed class Category
{
    public required string Key { get; init; }
    public required string Name { get; init; }
    public required string Glyph { get; init; }
    public required string Folder { get; init; }
    public List<TweakItem> Items { get; } = new();
    public string CountText => Items.Count == 1 ? "1 tweak" : $"{Items.Count} tweaks";

    public string StateSummary
    {
        get
        {
            var toggles = Items.Where(i => i.IsToggle).ToList();
            if (toggles.Count == 0) return "";
            var text = CountText;
            if (toggles.Count != Items.Count) text += $", {toggles.Count} of them toggle{(toggles.Count == 1 ? "" : "s")}";
            if (toggles.Any(t => t.ScriptPath != null && (t.IsReading || !t.HasStatus))) return text + ". Reading the current state…";
            int changed = toggles.Count(t => t.IsChanged), unknown = toggles.Count(t => t.Status == "unknown");
            text += changed == 0 ? ". None changed from Windows default" : $". {changed} changed from Windows default";
            if (unknown > 0) text += $", {unknown} could not be read";
            return text + ".";
        }
    }
}

public sealed class LogEntry
{
    public LogEntry(DateTime time, LogLevel level, string message) { Time = time; Level = level; Message = message; }
    public DateTime Time { get; }
    public LogLevel Level { get; }
    public string Message { get; }
    public string TimeText => Time.ToString("HH:mm:ss");
    public string LevelText => Level switch { LogLevel.Success => "Done", _ => Level.ToString() };
    public override string ToString() => $"{TimeText} {LevelText}: {Message}";
}

public sealed class CheckResult
{
    public required string Name { get; init; }
    public required CheckState State { get; init; }
    public required string Detail { get; init; }
    public string Hint { get; init; } = "";
    public string? Label { get; init; }
    public bool HasHint => !string.IsNullOrEmpty(Hint);
    public string Glyph => State switch { CheckState.Pass => "", CheckState.Warn => "", CheckState.Fail => "", CheckState.Info => "", _ => "" };
    public string StateText => Label ?? State switch { CheckState.Pass => "OK", CheckState.Warn => "Warning", CheckState.Fail => "Blocks anticheat", CheckState.Info => "Info", _ => "Unknown" };
}

public sealed class InfoRow
{
    public InfoRow(string label, string value) { Label = label; Value = value; }
    public string Label { get; }
    public string Value { get; }
}
