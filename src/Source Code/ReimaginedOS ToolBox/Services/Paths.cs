// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;

namespace ReimaginedOS.ToolBox.Services;

public static class Paths
{
    public static string SystemDrive => Environment.GetEnvironmentVariable("SystemDrive") ?? "C:";
    public static string ServiceBackup => Path.Combine(SystemDrive + "\\", "ReimaginedOS-ServiceBackup");
    public static string ProfilesFolder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "ReimaginedOS Profiles");
}
