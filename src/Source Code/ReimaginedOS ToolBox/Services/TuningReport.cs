// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public sealed class BackupItem
{
    public required string Name { get; init; }
    public required string Detail { get; init; }
    public required string Path { get; init; }
    public bool Exists => File.Exists(Path);
    public string StateText => Exists ? "Saved " + File.GetLastWriteTime(Path).ToString("yyyy-MM-dd HH:mm") : "Not on this PC";
}

public static class TuningReport
{
    public static string DataDir => System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "ReimaginedOS");
    public static string HardwareJson => System.IO.Path.Combine(DataDir, "hardware.json");
    public static string ReportText => System.IO.Path.Combine(DataDir, "autotune-report.txt");
    public static string UndervoltRollback => System.IO.Path.Combine(DataDir, "ryzenadj", "UNDERVOLT-ROLLED-BACK.txt");

    public sealed record Summary(List<InfoRow> Rows, List<string> Decisions, string RolledBack, bool Undervolt, string ClockVerdict);

    public static Summary? ReadAutotune()
    {
        try
        {
            if (!File.Exists(HardwareJson)) return null;
            var e = JsonDocument.Parse(File.ReadAllText(HardwareJson)).RootElement;
            var rows = new List<InfoRow>();
            var ran = e.Str("ranAt");
            rows.Add(new("Last run", DateTime.TryParse(ran, out var d) ? d.ToString("yyyy-MM-dd HH:mm") + (e.Str("mode") is { Length: > 0 } m ? $" ({m})" : "") : ran));
            if (e.TryGetProperty("cpu", out var cpu) && cpu.ValueKind == JsonValueKind.Object)
            {
                var name = cpu.Str("name");
                rows.Add(new("Processor", (name.Length > 0 ? name : cpu.Str("vendor").ToUpperInvariant()) + (e.Str("chassis") is { Length: > 0 } ch ? ", " + ch : "")));
                var b = cpu.Str("maxBeforeC"); var a = cpu.Str("maxAfterC");
                if (b.Length > 0 && b != "0" && b != "0.0") rows.Add(new("All-core load", $"{b} °C before, {a} °C after"));
                var ib = cpu.Str("idleBeforeC"); var ia = cpu.Str("idleAfterC");
                if (ib.Length > 0 && ib != "0" && ib != "0.0") rows.Add(new("Idle", $"{ib} °C before, {ia} °C after"));
            }
            var verdict = "";
            if (e.TryGetProperty("clock", out var clock) && clock.ValueKind == JsonValueKind.Object)
            {
                verdict = clock.Str("verdict");
                string Clk(string k) => clock.TryGetProperty(k, out var c) && c.ValueKind == JsonValueKind.Object ? $"{c.Str("single")} % one core, {c.Str("all")} % all cores" : "";
                if (Clk("before") is { Length: > 0 } cb) rows.Add(new("Clock before", cb + " (of the base clock)"));
                if (Clk("after") is { Length: > 0 } ca) rows.Add(new("Clock after", ca));
            }
            var tc = e.Str("thermalClass");
            if (tc.Length > 0) rows.Add(new("Thermal class", tc + (e.Str("thermalSource") == "load" ? " (measured under load)" : " (estimated at idle)")));
            var uv = e.Str("undervoltNote");
            rows.Add(new("Undervolt", uv.Length > 0 ? uv : e.Bool("undervolt") == true ? "Applied (curve " + e.Str("curve") + ")" : "None"));
            var decisions = e.List("decisions");
            var applied = e.List("applied");
            if (decisions.Count == 0 && applied.Count > 0) decisions = applied.Select(x => "Set " + x).ToList();
            return new Summary(rows, decisions, e.Str("rolledBack"), e.Bool("undervolt") == true, verdict);
        }
        catch (Exception ex)
        {
            LogService.Warn("Auto-tune report unreadable: " + ex.Message);
            return null;
        }
    }

    public static string? ReadUndervoltRollback()
    {
        try { return File.Exists(UndervoltRollback) ? File.ReadAllText(UndervoltRollback).Trim() : null; }
        catch { return null; }
    }

    public static List<BackupItem> Backups()
    {
        string sb = Paths.ServiceBackup;
        return new List<BackupItem>
        {
            new() { Name = "Windows default services", Detail = "Start value of every service, saved before the playbook changed any. Used by Restore default services.", Path = System.IO.Path.Combine(sb, "windows-default-services.reg") },
            new() { Name = "Wizard choices", Detail = "The options you picked in AME Wizard.", Path = System.IO.Path.Combine(sb, "options.txt") },
            new() { Name = "Network adapters (full)", Detail = "Complete export of the network adapter class key before tuning.", Path = System.IO.Path.Combine(sb, "nic-settings.reg") },
            new() { Name = "Network adapter values", Detail = "Every advanced NIC property the latency sweep changes. Put back by Undo performance tuning.", Path = System.IO.Path.Combine(DataDir, "nic-values-backup.json") },
            new() { Name = "MSI interrupt mode", Detail = "Interrupt mode and priority of each device before MSI mode. Put back by Undo performance tuning.", Path = System.IO.Path.Combine(sb, "msi-snapshot.json") },
            new() { Name = "Device power saving", Detail = "Device power-management values before they were turned off. Put back by Undo performance tuning.", Path = System.IO.Path.Combine(sb, "device-power-changes.txt") },
            new() { Name = "Power plan before tuning", Detail = "The power plan that was active before the ReimaginedOS power plan.", Path = System.IO.Path.Combine(DataDir, "PowerPlans", "backup", "active-before.pow") },
            new() { Name = "Original power plan", Detail = "Which power plan was active before ReimaginedOS first changed it. Used by Repair Intel turbo.", Path = System.IO.Path.Combine(DataDir, "PowerPlans", "backup", "original-scheme.json") },
            new() { Name = "Auto-tune power values", Detail = "Exact AC/DC values the hardware auto-tune replaced. Put back by Undo performance tuning.", Path = System.IO.Path.Combine(DataDir, "autotune-backup.json") },
        };
    }
}
