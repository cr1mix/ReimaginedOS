// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.Linq;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class Catalog
{
    public static List<Category> Categories { get; private set; } = new();
    public static IEnumerable<TweakItem> All => Categories.SelectMany(c => c.Items);

    private static readonly Dictionary<TweakItem, string?> StatusHashes = new();

    private static readonly Dictionary<string, string> Glyphs = new(StringComparer.OrdinalIgnoreCase)
    {
        ["CPU"] = "", ["GPU"] = "", ["Gaming"] = "", ["Network"] = "", ["Taskbar"] = "",
        ["Explorer"] = "", ["Windows"] = "", ["Privacy"] = "", ["Telemetry"] = "", ["System"] = "",
        ["Updates"] = "", ["Services"] = "", ["Security"] = "", ["Power"] = "", ["Storage"] = "",
        ["Apps"] = "", ["Repair"] = "", ["Guides"] = "", ["ToolBox Extras"] = "",
    };

    public static string? StatusHashOf(TweakItem t) => StatusHashes.GetValueOrDefault(t);

    public static void Load()
    {
        var cats = new List<Category>();
        StatusHashes.Clear();
        foreach (var s in PackCatalog.Sections())
        {
            var cat = new Category { Key = s.Key, Name = s.Name, Folder = Pack.Dir, Glyph = Glyphs.GetValueOrDefault(s.Name, "") };
            foreach (var f in s.Items)
            {
                if (!TweakMetadata.FitsThisWindows(f.Id)) continue;
                var item = new TweakItem
                {
                    Id = f.Id, CategoryKey = cat.Key, CategoryName = cat.Name, Title = CardTitles.For(f.Id, f.Title), Folder = Pack.PathOf(f.Folder),
                    Kind = f.Kind, ScriptPath = f.Script == null ? null : Pack.PathOf(f.Script), ParamName = f.Param,
                    OnText = f.OnText, OffText = f.OffText, DefaultIsOn = f.DefaultIsOn,
                };
                foreach (var a in f.Actions)
                    item.Actions.Add(new ActionItem
                    {
                        Label = a.Label, Path = a.Link ? a.Path : Pack.PathOf(a.Path), Arg = a.Arg, ParamName = a.Param,
                        IsLink = a.Link, IsInteractive = a.Console, SupportsSilent = a.Silent, Owner = item,
                    });
                StatusHashes[item] = f.StatusHash;
                TweakMetadata.Apply(item);
                cat.Items.Add(item);
            }
            cats.Add(cat);
        }
        Categories = cats;
        LogService.Info($"Tweaks loaded: {cats.Count} sections, {All.Count()} features ({All.Count(t => t.IsToggle)} toggles), pack {Pack.Hash[..8]}");
    }
}
