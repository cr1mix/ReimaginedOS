// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using Microsoft.UI.Xaml;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Controls;

public static class Ui
{
    public static Style Style(string key) => (Style)Application.Current.Resources[key];

    public static Style CheckIcon(CheckState s) => Style(s switch
    {
        CheckState.Pass => "StateIconPass",
        CheckState.Warn => "StateIconWarn",
        CheckState.Fail => "StateIconFail",
        _ => "StateIconNeutral",
    });

    public static Style CheckText(CheckState s) => Style(s switch
    {
        CheckState.Pass => "SuccessCaption",
        CheckState.Warn => "CautionCaption",
        CheckState.Fail => "CriticalCaption",
        _ => "SecondaryCaption",
    });

    public static Style LogLevelText(LogLevel l) => Style(l switch
    {
        LogLevel.Warning => "CautionCaption",
        LogLevel.Error => "CriticalCaption",
        LogLevel.Success => "SuccessCaption",
        LogLevel.Output => "TertiaryCaption",
        _ => "SecondaryCaption",
    });

    public static Style TweakStatus(TweakState s) => Style(s switch
    {
        TweakState.Changed => "AccentCaption",
        TweakState.Pending or TweakState.Unknown => "TertiaryCaption",
        _ => "SecondaryCaption",
    });

    public static Style RiskText(Risk r) => Style(r >= Risk.High ? "CriticalCaption" : "CautionCaption");
}
