// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.IO;
using System.Security.AccessControl;
using System.Security.Principal;

namespace ReimaginedOS.ToolBox.Services;

public static class SecureDir
{
    private static string? _root;

    public static string Root => _root ??= Resolve();

    private static string Resolve()
    {
        if (!Elevation.IsAdmin) return AppSettings.Folder;
        var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "ReimaginedOS", "ToolBox");
        try
        {
            var di = Directory.CreateDirectory(dir);
            var sec = new DirectorySecurity();
            sec.SetAccessRuleProtection(isProtected: true, preserveInheritance: false);
            const InheritanceFlags inherit = InheritanceFlags.ContainerInherit | InheritanceFlags.ObjectInherit;
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.LocalSystemSid, null), FileSystemRights.FullControl, inherit, PropagationFlags.None, AccessControlType.Allow));
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinAdministratorsSid, null), FileSystemRights.FullControl, inherit, PropagationFlags.None, AccessControlType.Allow));
            sec.AddAccessRule(new FileSystemAccessRule(new SecurityIdentifier(WellKnownSidType.BuiltinUsersSid, null), FileSystemRights.ReadAndExecute, inherit, PropagationFlags.None, AccessControlType.Allow));
            di.SetAccessControl(sec);
            return dir;
        }
        catch (Exception ex)
        {
            LogService.Warn("Secure folder unavailable, using the user profile: " + ex.Message);
            return AppSettings.Folder;
        }
    }
}
