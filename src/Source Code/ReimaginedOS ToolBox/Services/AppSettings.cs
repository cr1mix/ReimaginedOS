// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;
using System.Text.Json;

namespace ReimaginedOS.ToolBox.Services;

public sealed class AppSettings
{
    public static AppSettings Current { get; private set; } = new();

    public bool SimulationMode { get; set; }
    public bool RestorePointBeforeApply { get; set; } = true;
    public bool ConfirmRisky { get; set; } = true;
    public int Theme { get; set; }
    public System.Collections.Generic.Dictionary<string, DateTime> HiddenAdvice { get; set; } = new();

    public int WindowX { get; set; }
    public int WindowY { get; set; }
    public int WindowW { get; set; }
    public int WindowH { get; set; }
    public bool WindowMaximized { get; set; }

    public static string Folder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ReimaginedOS ToolBox");
    private static string FilePath => Path.Combine(Folder, "settings.json");
    private static bool _savedSimulation;

    public static void Load()
    {
        try
        {
            if (File.Exists(FilePath))
                Current = JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(FilePath)) ?? new AppSettings();
        }
        catch { Current = new AppSettings(); }
        _savedSimulation = Current.SimulationMode;
    }

    public static void Save()
    {
        try
        {
            Directory.CreateDirectory(Folder);
            var copy = (AppSettings)Current.MemberwiseClone();
            if (App.ArgSimulate) copy.SimulationMode = _savedSimulation;
            else _savedSimulation = copy.SimulationMode;
            File.WriteAllText(FilePath, JsonSerializer.Serialize(copy, new JsonSerializerOptions { WriteIndented = true }));
        }
        catch (Exception ex) { LogService.Error("Settings not saved: " + ex.Message); }
    }
}
