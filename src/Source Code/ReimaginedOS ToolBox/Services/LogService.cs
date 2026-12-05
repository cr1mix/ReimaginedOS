// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.ObjectModel;
using System.IO;
using System.Linq;
using Microsoft.UI.Dispatching;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class LogService
{
    public static ObservableCollection<LogEntry> Entries { get; } = new();
    public static event Action<LogEntry>? Added;
    private static DispatcherQueue? _dq;
    private static readonly object _fileLock = new();
    private static bool _rotated;
    private const long MaxLogBytes = 2 * 1024 * 1024;

    public static string FilePath => Path.Combine(AppSettings.Folder, "toolbox.log");

    public static void Attach(DispatcherQueue dq) => _dq = dq;

    public static void Info(string msg) => Add(LogLevel.Info, msg);
    public static void Warn(string msg) => Add(LogLevel.Warning, msg);
    public static void Error(string msg) => Add(LogLevel.Error, msg);
    public static void Success(string msg) => Add(LogLevel.Success, msg);
    public static void Output(string msg) => Add(LogLevel.Output, msg);

    private static void Add(LogLevel level, string msg)
    {
        var e = new LogEntry(DateTime.Now, level, msg.TrimEnd());
        try
        {
            lock (_fileLock)
            {
                Directory.CreateDirectory(AppSettings.Folder);
                var file = FilePath;
                if (!_rotated)
                {
                    _rotated = true;
                    var fi = new FileInfo(file);
                    if (fi.Exists && fi.Length > MaxLogBytes) File.Move(file, Path.Combine(AppSettings.Folder, "toolbox.old.log"), overwrite: true);
                }
                File.AppendAllText(file, $"{e.Time:yyyy-MM-dd HH:mm:ss} [{level}] {e.Message}{Environment.NewLine}");
            }
        }
        catch { }

        void push()
        {
            Entries.Add(e);
            while (Entries.Count > 2000) Entries.RemoveAt(0);
            Added?.Invoke(e);
        }
        var dq = _dq ?? App.UiQueue;
        if (dq == null || dq.HasThreadAccess) push();
        else dq.TryEnqueue(push);
    }

    public static string Dump() => string.Join(Environment.NewLine, Entries.Select(e => $"{e.Time:HH:mm:ss} [{e.Level}] {e.Message}"));
}
