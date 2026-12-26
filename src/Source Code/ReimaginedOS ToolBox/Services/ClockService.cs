// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

/// <summary>Measures the processor clock under load with Scripts\ros-cpu.ps1. Changes nothing.</summary>
public static class ClockService
{
    public sealed record Result(CheckState State, string Title, string Detail, List<InfoRow> Rows, bool OwnOldPlan);

    public static async Task<Result> MeasureAsync()
    {
        if (!await Pack.EnsureAsync()) return Unreadable("The scripts could not be unpacked.");
        var r = await ScriptRunner.ReadScriptAsync(Pack.CpuScript, "-Report", 120_000);
        var json = r.Output.Split('\n').Select(l => l.Trim()).LastOrDefault(l => l.StartsWith('{'));
        if (json == null) return Unreadable("The measurement gave no result. The Log page has the details.");
        JsonElement e;
        try { e = JsonDocument.Parse(json).RootElement.Clone(); }
        catch (JsonException ex) { LogService.Warn("Clock check: " + ex.Message); return Unreadable("The result could not be read."); }

        var rows = new List<InfoRow> { new("Processor", e.Str("cpu")), new("Base clock", e.Int("baseMHz") is > 0 and var b ? $"{b} MHz" : "Unknown") };
        var old = e.Bool("ownPlan") == true && !e.Str("ownPlanVersion").StartsWith("0.3", StringComparison.Ordinal);
        if (e.Bool("measured") != true) return new Result(CheckState.Unknown, "The clock could not be measured", "Windows' processor counters gave no answer.", rows, old);

        rows.Add(new("Highest clock seen", $"{e.Int("peakMHz")} MHz"));
        rows.Add(new("One core under load", $"{e.Str("single")} % of the base clock"));
        rows.Add(new("All cores under load", $"{e.Str("all")} % of the base clock"));
        var caps = e.List("caps");
        rows.Add(new("Limited by", caps.Count > 0 ? string.Join("\n", caps) : "Nothing Windows can see"));

        if (e.Bool("vm") == true) return new Result(CheckState.Info, "This is a virtual machine", "The host decides the clock, so turbo can't be judged here.", rows, old);
        if (e.Bool("turbo") == true) return new Result(CheckState.Pass, "Turbo works", "The processor runs above its base clock under load.", rows, old);
        return new Result(CheckState.Warn, "No turbo under load",
            old && e.Str("vendor") == "intel" ? "The power plan from ReimaginedOS 0.2.0 is active. Use Repair Intel turbo first, restart, then check again."
                : caps.Count > 0 ? "Something in Windows limits the clock, see Limited by."
                : "Windows does not limit it, so it is probably a BIOS setting (Intel Turbo Boost or AMD Core Performance Boost), a power limit, or cooling.", rows, old);
    }

    private static Result Unreadable(string why) => new(CheckState.Unknown, "The clock could not be measured", why, new(), false);
}
