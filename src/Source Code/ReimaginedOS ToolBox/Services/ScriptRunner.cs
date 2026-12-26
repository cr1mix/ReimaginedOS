// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace ReimaginedOS.ToolBox.Services;

public sealed record RunResult(int ExitCode, string Output, bool Simulated = false, bool TimedOut = false)
{
    public bool Ok => ExitCode == 0 && !TimedOut;
}

public static class ScriptRunner
{
    private static readonly SemaphoreSlim _applyLock = new(1, 1);
    private static bool _restorePointDone;
    private static string PowerShellExe => Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe");
    private static string CmdExe => Path.Combine(Environment.SystemDirectory, "cmd.exe");

    public static bool CanApply => Elevation.IsAdmin || AppSettings.Current.SimulationMode;

    public static async Task<RunResult> ReadPowerShellAsync(string script, int timeoutMs = 120_000, bool logOutput = false)
    {
        script = "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8\n" + script;
        if (script.Length < 6000)
        {
            var enc = Convert.ToBase64String(Encoding.Unicode.GetBytes(script));
            return await RunAsync(PowerShellExe, "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand " + enc, null, timeoutMs, logOutput);
        }
        var dir = Path.Combine(SecureDir.Root, "tmp");
        Directory.CreateDirectory(dir);
        var file = Path.Combine(dir, "read-" + Guid.NewGuid().ToString("N") + ".ps1");
        await File.WriteAllTextAsync(file, script, new UTF8Encoding(true));
        try { return await RunAsync(PowerShellExe, $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"{file}\"", null, timeoutMs, logOutput); }
        finally { try { File.Delete(file); } catch { } }
    }

    /// <summary>Runs a packed script that only reads or measures.</summary>
    public static Task<RunResult> ReadScriptAsync(string ps1, string args, int timeoutMs) =>
        RunAsync(PowerShellExe, $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"{ps1}\" {args}", Path.GetDirectoryName(ps1), timeoutMs, false);

    public static async Task<RunResult> ApplyScriptAsync(string ps1, string paramName, string? value, string label)
    {
        var p = value == null || paramName.Length == 0 ? "" : value.Length == 0 ? $" -{paramName}" : $" -{paramName} {value}";
        var args = $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"{ps1}\"" + p;
        return await ApplyAsync(PowerShellExe, args, Path.GetDirectoryName(ps1), label, $"powershell -File \"{ps1}\"" + p);
    }

    public static async Task<RunResult> ApplyCmdAsync(string cmdFile, bool silent, string label)
    {
        var args = $"/d /c \"\"{cmdFile}\"{(silent ? " /silent" : "")}\"";
        return await ApplyAsync(CmdExe, args, Path.GetDirectoryName(cmdFile), label, $"\"{cmdFile}\"{(silent ? " /silent" : "")}");
    }

    public static async Task<RunResult> ApplyPowerShellCommandAsync(string script, string label)
    {
        var enc = Convert.ToBase64String(Encoding.Unicode.GetBytes(script));
        return await ApplyAsync(PowerShellExe, "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand " + enc, null, label, "powershell: " + script.Split('\n')[0].Trim() + " ...");
    }

    public static void OpenInteractive(string cmdFile, string label)
    {
        if (AppSettings.Current.SimulationMode) { LogService.Info($"[SIM] would open interactive console: \"{cmdFile}\""); return; }
        if (!Elevation.IsAdmin) { LogService.Warn("Read-only mode - restart the ToolBox as administrator to run " + label); return; }
        LogService.Info("Opening " + label + " in a console window (it asks questions)");
        Process.Start(new ProcessStartInfo(cmdFile) { UseShellExecute = true, WorkingDirectory = Path.GetDirectoryName(cmdFile) });
    }

    public static void OpenUrl(string target)
    {
        try { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); }
        catch (Exception ex) { LogService.Error("Could not open " + target + ": " + ex.Message); }
    }

    public static void OpenFolder(string? path)
    {
        if (string.IsNullOrEmpty(path) || !Directory.Exists(path)) { LogService.Warn("Folder not found: " + path); return; }
        Process.Start(new ProcessStartInfo("explorer.exe", "\"" + path + "\"") { UseShellExecute = true });
    }

    private static async Task<RunResult> ApplyAsync(string exe, string args, string? cwd, string label, string display)
    {
        if (AppSettings.Current.SimulationMode)
        {
            LogService.Info($"[SIM] {label}: would run {display}");
            await Task.Delay(250);
            return new RunResult(0, "", Simulated: true);
        }
        if (!Elevation.IsAdmin)
        {
            LogService.Warn($"Read-only mode - restart the ToolBox as administrator to apply: {label}");
            return new RunResult(5, "access denied (not elevated)");
        }
        if (!await Pack.EnsureAsync()) return new RunResult(2, "the scripts could not be unpacked");

        Interlocked.Increment(ref _applying);
        await _applyLock.WaitAsync();
        try
        {
            await EnsureRestorePointAsync();
            LogService.Info($"{label}: running {display}");
            var r = await RunAsync(exe, args, cwd, 15 * 60_000, logOutput: true);
            if (r.TimedOut) LogService.Error($"{label}: timed out");
            else if (r.ExitCode != 0) LogService.Warn($"{label}: finished with exit code {r.ExitCode}");
            else LogService.Success($"{label}: done");
            return r;
        }
        finally { _applyLock.Release(); Interlocked.Decrement(ref _applying); }
    }

    private static int _applying;
    public static bool IsApplying => Volatile.Read(ref _applying) > 0;

    private static async Task EnsureRestorePointAsync()
    {
        if (_restorePointDone || !AppSettings.Current.RestorePointBeforeApply) return;
        _restorePointDone = true;
        LogService.Info("Creating a System Restore point before the first change (Settings > turn off to skip)...");
        const string rp = "$ProgressPreference = 'SilentlyContinue'; try { Enable-ComputerRestore -Drive ($env:SystemDrive + '\\') -ErrorAction SilentlyContinue } catch {}; " +
                          "try { Checkpoint-Computer -Description 'ReimaginedOS ToolBox' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop -WarningAction Stop; 'restore point created' } " +
                          "catch { 'restore point skipped: ' + $_.Exception.Message }";
        await RunAsync(PowerShellExe, "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand " + Convert.ToBase64String(Encoding.Unicode.GetBytes(rp)), null, 10 * 60_000, logOutput: true);
    }

    private static async Task<RunResult> RunAsync(string exe, string args, string? cwd, int timeoutMs, bool logOutput)
    {
        var psi = new ProcessStartInfo(exe, args)
        {
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            RedirectStandardInput = true,
            StandardOutputEncoding = Encoding.UTF8,
            StandardErrorEncoding = Encoding.UTF8,
            WorkingDirectory = cwd ?? Environment.SystemDirectory,
        };
        var sb = new StringBuilder();
        using var p = new Process { StartInfo = psi, EnableRaisingEvents = true };
        void onLine(string? line)
        {
            if (line == null) return;
            // Windows PowerShell writes progress and errors to a redirected stderr as CLIXML
            if (line.StartsWith("#< CLIXML", StringComparison.Ordinal)) return;
            var bare = line.Trim();
            if (bare.Length > 0 && bare.Trim('-', '\\', '|', '/').Length == 0) return;   // winget spinner frames
            if (line.StartsWith("<Objs ", StringComparison.Ordinal))
            {
                var err = new StringBuilder();
                foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(line, "<S S=\"Error\">(.*?)</S>")) err.Append(m.Groups[1].Value);
                line = System.Net.WebUtility.HtmlDecode(err.ToString().Replace("_x000D_", "").Replace("_x000A_", " ")).Trim();
                if (line.Length == 0) return;
            }
            lock (sb) sb.AppendLine(line);
            if (logOutput && !string.IsNullOrWhiteSpace(line) && !IsBanner(line)) LogService.Output(line);
        }
        p.OutputDataReceived += (_, e) => onLine(e.Data);
        p.ErrorDataReceived += (_, e) => onLine(e.Data);
        try
        {
            p.Start();
        }
        catch (Exception ex)
        {
            LogService.Error($"Could not start {exe}: {ex.Message}");
            return new RunResult(-1, ex.Message);
        }
        p.StandardInput.Close();
        p.BeginOutputReadLine();
        p.BeginErrorReadLine();
        using var cts = new CancellationTokenSource(timeoutMs);
        try { await p.WaitForExitAsync(cts.Token); }
        catch (OperationCanceledException)
        {
            try { p.Kill(entireProcessTree: true); } catch { }
            return new RunResult(-1, sb.ToString(), TimedOut: true);
        }
        p.WaitForExit();
        return new RunResult(p.ExitCode, sb.ToString());
    }

    private static bool IsBanner(string line)
    {
        int art = 0;
        foreach (var ch in line) if (ch is '█' or '╗' or '╔' or '╝' or '╚' or '═' or '║') art++;
        return art > 4 || line.StartsWith("ReimaginedOS by cr1mix") || line.StartsWith("Press any key") || line.StartsWith("Appuyez");
    }
}
