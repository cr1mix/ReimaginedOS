// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
// Starts a program as the signed-in user instead of as administrator. A game or browser must not inherit the ToolBox's rights.
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;

namespace ReimaginedOS.ToolBox.Services;

public static class UserLaunch
{
    private static string Explorer => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe");

    /// <summary>Opens a web or launcher address (steam://...) or a program. False when it could not start.</summary>
    public static bool Open(string target, string arguments = "")
    {
        bool address = target.Contains("://");
        try
        {
            if (!Elevation.IsAdmin)
            {
                Process.Start(new ProcessStartInfo(target) { UseShellExecute = true, Arguments = arguments, WorkingDirectory = address ? "" : Path.GetDirectoryName(target) ?? "" });
                return true;
            }
            var (exe, args, cwd) = address ? (Explorer, $"\"{target}\"", null) : (target, arguments, Path.GetDirectoryName(target));
            if (AsShellUser(exe, args, cwd)) return true;
            // Explorer hands the request to the desktop, which also runs without administrator rights
            Process.Start(new ProcessStartInfo(Explorer, $"\"{target}\"") { UseShellExecute = false });
            return true;
        }
        catch (Exception ex) { LogService.Error("Could not start: " + ex.Message); return false; }
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct StartupInfo
    {
        public int Size; public string? Reserved, Desktop, Title;
        public int X, Y, XSize, YSize, XChars, YChars, Fill, Flags; public short Show, Reserved2; public IntPtr Reserved3, In, Out, Err;
    }
    [StructLayout(LayoutKind.Sequential)] private struct ProcessInfo { public IntPtr Process, Thread; public int Pid, Tid; }

    [DllImport("user32.dll")] private static extern IntPtr GetShellWindow();
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr w, out int pid);
    [DllImport("kernel32.dll", SetLastError = true)] private static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr h);
    [DllImport("advapi32.dll", SetLastError = true)] private static extern bool OpenProcessToken(IntPtr p, uint access, out IntPtr token);
    [DllImport("advapi32.dll", SetLastError = true)] private static extern bool DuplicateTokenEx(IntPtr token, uint access, IntPtr attr, int level, int type, out IntPtr copy);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateProcessWithTokenW(IntPtr token, uint logon, string? app, System.Text.StringBuilder cmd, uint flags, IntPtr env, string? cwd, ref StartupInfo si, out ProcessInfo pi);

    private static bool AsShellUser(string exe, string args, string? cwd)
    {
        IntPtr process = IntPtr.Zero, token = IntPtr.Zero, copy = IntPtr.Zero;
        try
        {
            var shell = GetShellWindow();
            if (shell == IntPtr.Zero || GetWindowThreadProcessId(shell, out var pid) == 0) return false;
            process = OpenProcess(0x1000, false, pid);
            if (process == IntPtr.Zero || !OpenProcessToken(process, 0x0002, out token)) return false;
            if (!DuplicateTokenEx(token, 0x0001 | 0x0002 | 0x0008 | 0x0080 | 0x0100, IntPtr.Zero, 2, 1, out copy)) return false;
            var si = new StartupInfo { Size = Marshal.SizeOf<StartupInfo>() };
            var cmd = new System.Text.StringBuilder($"\"{exe}\" {args}".TrimEnd());
            if (!CreateProcessWithTokenW(copy, 0, null, cmd, 0, IntPtr.Zero, string.IsNullOrEmpty(cwd) ? null : cwd, ref si, out var pi)) return false;
            CloseHandle(pi.Process); CloseHandle(pi.Thread);
            return true;
        }
        finally { foreach (var h in new[] { process, token, copy }) if (h != IntPtr.Zero) CloseHandle(h); }
    }
}
