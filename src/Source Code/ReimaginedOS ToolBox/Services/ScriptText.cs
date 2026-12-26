// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Linq;

namespace ReimaginedOS.ToolBox.Services;

public static class ScriptText
{
    public static string LastLine(string? output, int max = 200)
    {
        if (string.IsNullOrEmpty(output)) return "";
        var l = output.Split('\n').Select(x => x.Trim())
            .Where(x => x.Length > 0 && !x.StartsWith("#<") && !x.StartsWith("<Objs") && !x.StartsWith("DET|") && x.Trim('-', '\\', '|', '/').Length > 0)
            .LastOrDefault() ?? "";
        return l.Length > max ? l[..max] + "..." : l;
    }
}
