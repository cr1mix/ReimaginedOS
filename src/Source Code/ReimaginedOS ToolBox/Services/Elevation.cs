// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Threading;

namespace ReimaginedOS.ToolBox.Services;

public static class Elevation
{
    public static bool IsAdmin { get; } = CheckAdmin();

    private static bool CheckAdmin()
    {
        using var id = WindowsIdentity.GetCurrent();
        return new WindowsPrincipal(id).IsInRole(WindowsBuiltInRole.Administrator);
    }

    public static bool TryRelaunchElevated(IEnumerable<string> args)
    {
        try
        {
            var exe = Environment.ProcessPath ?? Process.GetCurrentProcess().MainModule!.FileName;
            var psi = new ProcessStartInfo(exe)
            {
                UseShellExecute = true,
                Verb = "runas",
                Arguments = string.Join(" ", args.Select(a => a.Contains(' ') ? "\"" + a + "\"" : a)),
            };
            Process.Start(psi);
            return true;
        }
        catch (Win32Exception) { return false; }
        catch (Exception ex) { LogService.Error("Elevation failed: " + ex.Message); return false; }
    }

    [DllImport("wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool WTSQuerySessionInformation(IntPtr server, int session, int infoClass, out IntPtr buffer, out int bytes);
    [DllImport("wtsapi32.dll")] private static extern void WTSFreeMemory(IntPtr p);

    public static string? OtherSignedInUser { get; } = FindOtherUser();

    private static string? FindOtherUser()
    {
        try
        {
            if (!WTSQuerySessionInformation(IntPtr.Zero, -1, 5 , out var buf, out _)) return null;
            var sessionUser = Marshal.PtrToStringUni(buf);
            WTSFreeMemory(buf);
            if (string.IsNullOrWhiteSpace(sessionUser)) return null;
            return sessionUser.Equals(Environment.UserName, StringComparison.OrdinalIgnoreCase) ? null : sessionUser;
        }
        catch { return null; }
    }

    private const string MutexName = "Local\\ReimaginedOS.ToolBox.Instance";
    private static Mutex? _instance;

    public static bool AnotherInstanceRunning()
    {
        bool exists;
        try { exists = Mutex.TryOpenExisting(MutexName, out var m) && m != null; }
        catch (UnauthorizedAccessException) { exists = true; }
        if (!exists) return false;

        var me = Environment.ProcessId;
        var other = Process.GetProcessesByName("reimaginedos_toolbox").FirstOrDefault(p => p.Id != me && p.MainWindowHandle != IntPtr.Zero);
        if (other != null) { ShowWindow(other.MainWindowHandle, 9 ); SetForegroundWindow(other.MainWindowHandle); }
        return true;
    }

    public static void ClaimInstance() => _instance ??= new Mutex(false, MutexName);

    public static void ReleaseInstance() { _instance?.Dispose(); _instance = null; }

    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr h, int cmd);
}
