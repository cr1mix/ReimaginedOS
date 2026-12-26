// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Win32;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class NativeStatus
{
    private sealed record Reader(string Hash, Func<string?> Read, bool Slow = false);

    private const string Adv = @"HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced";
    private const string Cdm = @"HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager";
    private const string Personalize = @"HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";
    private const string DesktopIcons = @"HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel";
    private const string MemMgmt = @"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management";
    private const string Graphics = @"HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers";
    private const string SysPolicy = @"HKLM\SOFTWARE\Policies\Microsoft\Windows\System";
    private const string NicClass = @"HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}";
    private const string DisplayClass = @"HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}";
    private const string NicSkip = @"WAN Miniport|Kernel Debug|Virtual|Loopback|Teredo|ISATAP|6to4|Bluetooth|Wlan|Wi-Fi|Wifi|Wireless|802\.11|Hyper-V|VPN|TAP-";

    private static readonly Guid SubProcessor = new("54533251-82be-4824-96c1-47b60b740d00");
    private static readonly Guid PerfBoostMode = new("be337238-0d82-4146-a960-4f3749d470c7");
    private static readonly Guid CpMinCores = new("0cc5b647-c1df-4637-891a-dec35c318583");
    private static readonly Guid IdleDisable = new("5d76a2ca-e8c0-402f-a133-2158492d58ad");

    private static readonly Dictionary<string, Reader> Readers = new(StringComparer.OrdinalIgnoreCase)
    {
        ["12-Services/Search"] = new("aa2e2fcaded2cdb3", () =>
            OnOff(!(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search", "DisableSearch"), 1) || Eq(N(@"HKLM\SYSTEM\CurrentControlSet\Services\WSearch", "Start"), 4)))),
        ["12-Services/Bluetooth"] = new("249d78b49e55e846", () => ServiceOn("bthserv")),
        ["12-Services/DiagTrack"] = new("121607f9ebb498b3", () => ServiceOn("DiagTrack")),
        ["12-Services/Hyper-V"] = new("a0196c141c1e25f6", () => ServiceOn("HvHost")),
        ["12-Services/Printing"] = new("9d6f866f6cc8c72a", () => ServiceOn("Spooler")),
        ["12-Services/Proxy-VPN"] = new("7ad96584a787e2cb", () => ServiceOn("RasMan")),
        ["12-Services/Remote-Desktop"] = new("cce0e40c760f054b", () => ServiceOn("TermService")),
        ["12-Services/SysMain"] = new("3cde4612d51696d1", () => ServiceOn("SysMain")),
        ["12-Services/Telephone"] = new("37571bd4edc5440a", () => ServiceOn("PhoneSvc")),
        ["12-Services/Wi-Fi"] = new("a004edf61b242804", () => ServiceOn("WlanSvc")),
        ["12-Services/Xbox"] = new("d21674c529c15c1c", () => ServiceOn("XblAuthManager")),
        ["16-Apps/ReimaginedOS-Notepad"] = new("150167815b7d62a7", () => AppInstalled("notepad")),
        ["16-Apps/ReimaginedOS-Calculator"] = new("4524684994e32ac2", () => AppInstalled("calc")),
        ["16-Apps/ReimaginedOS-Image-Viewer"] = new("47eac2764b753c3b", () => AppInstalled("viewer")),
        ["16-Apps/ReimaginedOS-Task-Manager"] = new("1949732b84724961", () => AppInstalled("taskmgr")),
        ["16-Apps/ReimaginedOS-Snip"] = new("f35bac6b069efd57", () => AppInstalled("snip")),
        ["10-System/Automatic-Maintenance"] = new("ff17eb8228cc5fd4", () => OnOff(!Eq(N(@"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\Maintenance", "MaintenanceDisabled"), 1))),
        ["5-Taskbar/Small-Taskbar-Buttons"] = new("f2524b79b697a19a", () => OnOff(Eq(N(Adv, "TaskbarSi"), 0))),
        ["7-Windows/Photo-Viewer"] = new("3f49918cb328bb4e", () => OnOff(Eq(N(@"HKLM\SOFTWARE\Microsoft\Windows Photo Viewer\Capabilities\FileAssociations", ".png"), "PhotoViewer.FileAssoc.Png"))),
        ["1-CPU/Background-Apps"] = new("a56b64b73957c337", () =>
            OnOff(!(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy", "LetAppsRunInBackground"), 2)
                || Eq(N(@"HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications", "GlobalUserDisabled", 0), 1)))),
        ["1-CPU/Core-Parking"] = new("5daae59eaa1d5fe6", () => PowerIs(CpMinCores, 100)),
        ["1-CPU/CPU-Boost"] = new("8038817105120a83", () => PowerIs(PerfBoostMode, 2)),
        ["1-CPU/Cpu-Idle-States"] = new("bd5e31a2f251d9e6", () => PowerIs(IdleDisable, 1)),
        ["1-CPU/Downfall-Mitigation"] = new("1f9f4f0c969ec87b", () =>
            OnOff((ToInt(N(MemMgmt, "FeatureSettingsOverride", 0)) & 0x2000000) != 0)),
        ["1-CPU/NVMe-Performance"] = new("1094bb7bda980a78", () =>
            OnOff(Eq(V(@"HKLM\SYSTEM\CurrentControlSet\Services\stornvme\Parameters\Device", "IdlePowerMode"), 0))),
        ["1-CPU/Power-Throttling"] = new("45638a9fb86aec0a", () =>
        {
            var k = @"HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling";
            return OnOff(Eq(V(k, "PowerThrottlingOff"), 1) || Eq(V(k, "DefaultPowerThrottlingPolicy"), 0));
        }),
        ["1-CPU/Spectre-Mitigations"] = new("83e57315a6c95ae9", () =>
        {
            var o = IntOrNull(N(MemMgmt, "FeatureSettingsOverride"));
            var m = IntOrNull(N(MemMgmt, "FeatureSettingsOverrideMask"));
            return OnOff(o != null && (o & 3) == 3 && m != null && (m & 3) == 3);
        }),
        ["1-CPU/Timer-Resolution"] = new("dee42443197fc416", () =>
            OnOff(Eq(V(@"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel", "GlobalTimerResolutionRequests"), 1))),

        ["10-System/BITS"] = new("48cf5dcdbeb35f3c", () => OnOff(Eq(N(@"HKLM\SYSTEM\CurrentControlSet\Services\BITS", "Start"), 4))),
        ["10-System/DEP-Policy"] = new("04f6a81916bf37fd", () => BcdLine(@"^nx\s")?.Split(' ', StringSplitOptions.RemoveEmptyEntries)[^1] ?? "OptIn", Slow: true),
        ["10-System/Error-Reporting"] = new("c7bf903198689fc7", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting", "Disabled"), 1))),
        ["10-System/Fast-Startup"] = new("77e0b06f336bb68d", () =>
            OnOff(Eq(V(@"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Power", "HiberbootEnabled", 1), 1))),
        ["10-System/Hibernate"] = new("a420a18e5cd7086a", () =>
        {
            var k = @"HKLM\SYSTEM\CurrentControlSet\Control\Power";
            var he = V(k, "HibernateEnabled") ?? V(k, "HibernateEnabledDefault");
            return he == null ? "unknown" : OnOff(Eq(he, 1));
        }),
        ["10-System/Memory-Compression"] = new("0952cfeb8fcc4945", MemoryCompression, Slow: true),
        ["10-System/Reserved-Storage"] = new("3a1b0846917108da", ReservedStorage, Slow: true),
        ["10-System/Safe-Mode"] = new("f7022d2f48a9a0fc", () => BcdLine("safeboot") ?? "normal", Slow: true),
        ["10-System/Start-Suggestions"] = new("50c5f02059c2142c", () =>
            OnOff(Eq(N(Cdm, "SystemPaneSuggestionsEnabled", 1), 0) || Eq(N(Adv, "Start_IrisRecommendations", 1), 0))),
        ["10-System/Suggested-App-Installs"] = new("1e19815e93eed425", () => OnOff(Eq(V(Cdm, "SilentInstalledAppsEnabled", 1), 0))),

        ["11-Updates/Driver-Updates"] = new("e9db2679561a3569", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate", "ExcludeWUDriversInQualityUpdate"), 1))),
        ["11-Updates/No-Forced-Update-Reboots"] = new("05ad21041316a623", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU", "NoAutoRebootWithLoggedOnUsers"), 1))),
        ["11-Updates/Store-Auto-Updates"] = new("4b39f99d1209c338", () =>
            OnOff(!Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\WindowsStore", "AutoDownload"), 2))),

        ["13-Security/Defender-Restore"] = new("858fbfc4d76c97a2", () =>
            KeyExists(@"HKLM\SYSTEM\CurrentControlSet\Services\WinDefend") ? "possible" : "nokeys"),

        ["2-GPU/AMD-Profile"] = new("350a8e8b1bacb649", AmdGpu),
        ["2-GPU/Gpu-Scheduling"] = new("6a064ebdb9d3e1d0", () => OnOff(Eq(V(Graphics, "HwSchMode", 1), 2))),
        ["2-GPU/Gpu-Timeout"] = new("d22b4b36251cc847", () => OnOff(Ge(N(Graphics, "TdrDelay", 2), 8))),
        ["2-GPU/Multi-Plane-Overlay"] = new("182aa71cb7760e0a", () => OnOff(Eq(V(@"HKLM\SOFTWARE\Microsoft\Windows\Dwm", "OverlayTestMode"), 5))),
        ["2-GPU/Nvidia-Telemetry"] = new("fe2560345099e0b5", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\NVIDIA Corporation\Global\FTS", "EnableRID66610_20160715_152522477", 1), 0))),
        ["2-GPU/Shader-Cleanup"] = new("21358c2a74179d91", () =>
            OnOff(KeyExists(@"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tree\ReimaginedOS-ShaderClean"))),

        ["3-Gaming/Fullscreen-Optimizations"] = new("5eb67f84fdbf2d5d", () =>
        {
            var k = @"HKCU\System\GameConfigStore";
            return OnOff(KeyExists(k) && (Eq(V(k, "GameDVR_HonorUserFSEBehaviorMode"), 1) || Eq(V(k, "GameDVR_DXGIHonorFSEWindowsCompatible"), 1)));
        }),
        ["3-Gaming/Game-DVR"] = new("79168e7d59db175e", () =>
            OnOff(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR", "AllowGameDVR"), 0) || Eq(N(@"HKCU\System\GameConfigStore", "GameDVR_Enabled"), 0))),
        ["3-Gaming/Game-Mode"] = new("83999cc515886276", () => OnOff(Ne(V(@"HKCU\Software\Microsoft\GameBar", "AutoGameModeEnabled", 1), 0))),
        ["3-Gaming/Windowed-Games"] = new("50992ab02f9691bd", () =>
            OnOff(Regex.IsMatch(PsString(N(@"HKCU\Software\Microsoft\DirectX\UserGpuPreferences", "DirectXUserGlobalSettings")), @"(^|;)\s*SwapEffectUpgradeEnable=1", RegexOptions.IgnoreCase))),
        ["3-Gaming/Games-Task-Priority"] = new("480f53fcf7bea2c7", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games", "Scheduling Category", "Medium"), "High"))),
        ["3-Gaming/Input-Latency-Pack"] = new("645b13a81e0a0d0b", () =>
            OnOff(WiredNics(allowEmptyId: true).Any(n => Eq(N(n, "PnPCapabilities"), 24)))),
        ["3-Gaming/Per-Game-Boost"] = new("d8f1258d38fa4439", PerGameBoost),
        ["3-Gaming/Pointer-Precision"] = new("3c6aa34636f49054", () =>
            OnOff(!PsString(N(@"HKCU\Control Panel\Mouse", "MouseSpeed", "1")).Trim().Equals("0", StringComparison.OrdinalIgnoreCase))),
        ["3-Gaming/System-Responsiveness-10"] = new("c238c58964992205", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile", "SystemResponsiveness", 20), 10))),
        ["3-Gaming/Typing-Insights"] = new("12bd1a2dfbfe1e0b", () => OnOff(Eq(V(@"HKCU\SOFTWARE\Microsoft\input\Settings", "InsightsEnabled"), 0))),

        ["4-Network/Delivery-Optimization-P2P"] = new("f93b00742fa2bbc8", () =>
        {
            var m = N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization", "DODownloadMode")
                    ?? N(@"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config", "DODownloadMode", 1);
            return OnOff(Eq(m, 1) || Eq(m, 2) || Eq(m, 3));
        }),
        ["4-Network/ICMP-Redirect"] = new("8a3a0d2f8c83a8d1", () =>
            OnOff(Eq(V(@"HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters", "EnableICMPRedirect", 1), 0))),
        ["4-Network/LMHOSTS-Lookup"] = new("a154443a1ddcaf49", () =>
            OnOff(Eq(V(@"HKLM\SYSTEM\CurrentControlSet\Services\NetBT\Parameters", "EnableLMHOSTS", 1), 0))),
        ["4-Network/NIC-Green-Ethernet"] = new("ffc048c8f41e8bb2", () =>
            OnOff(WiredNics(allowEmptyId: false).Any(n => N(n, "*EEE") is { } v && PsString(v).Equals("0", StringComparison.OrdinalIgnoreCase)))),
        ["4-Network/Prefer-IPv4"] = new("ec7935c56472b5b2", () =>
            OnOff(IntOrNull(N(@"HKLM\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters", "DisabledComponents")) is { } c && (c & 0x20) != 0)),
        ["4-Network/SMBv1"] = new("2a3865dbc86559fb", Smb1),
        ["4-Network/Teredo"] = new("0515cb005565f937", Teredo, Slow: true),

        ["5-Taskbar/Centered-Taskbar"] = new("4f721adce4ed4dfa", () => OnOff(Eq(V(Adv, "TaskbarAl", 1), 1))),
        ["5-Taskbar/Chat-Button"] = new("e25aa81e064a5ca8", () => OnOff(Ne(V(Adv, "TaskbarMn", 1), 0))),
        ["5-Taskbar/Combine-Taskbar-Buttons"] = new("d17a5ac4beb30526", () => OnOff(Eq(V(Adv, "TaskbarGlomLevel", 0), 0))),
        ["5-Taskbar/Copilot-Button"] = new("0c761b6cbd401c15", () => OnOff(Eq(V(Adv, "ShowCopilotButton", 0), 1))),
        ["5-Taskbar/Seconds-In-Clock"] = new("474f43366f8bfc1c", () => OnOff(Eq(V(Adv, "ShowSecondsInSystemClock"), 1))),
        ["5-Taskbar/Task-View-Button"] = new("e39a59a47aeea38b", () => OnOff(Eq(V(Adv, "ShowTaskViewButton", 1), 1))),
        ["5-Taskbar/Taskbar-End-Task"] = new("061201f4ec6930ed", () => OnOff(Eq(V(Adv + @"\TaskbarDeveloperSettings", "TaskbarEndTask"), 1))),
        ["5-Taskbar/Taskbar-Search"] = new("9615eb1411f3793f", () =>
            OnOff(Ne(V(@"HKCU\Software\Microsoft\Windows\CurrentVersion\Search", "SearchboxTaskbarMode", 1), 0))),
        ["5-Taskbar/Widgets-Button"] = new("8ebda0d27e3da50a", () =>
            OnOff(!(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Dsh", "AllowNewsAndInterests"), 0) || Eq(N(Adv, "TaskbarDa", 1), 0)))),

        ["6-Explorer/Classic-Context-Menu"] = new("d818807f57f50479", () =>
            OnOff(KeyExists(@"HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"))),
        ["6-Explorer/Open-To-This-PC"] = new("4a9b1bf1848c699e", () => OnOff(Eq(N(Adv, "LaunchTo"), 1))),
        ["6-Explorer/File-Extensions"] = new("3327c8a4db361290", () => OnOff(Eq(V(Adv, "HideFileExt", 1), 0))),
        ["6-Explorer/Hidden-Files"] = new("07b5906407e70ece", () => OnOff(Eq(V(Adv, "Hidden", 2), 1))),
        ["6-Explorer/Recycle-Bin-On-Desktop"] = new("49c785d276b2f996", () => OnOff(Eq(V(DesktopIcons, "{645FF040-5081-101B-9F08-00AA002F954E}", 0), 0))),
        ["6-Explorer/SearchHost-Restore"] = new("71f6cf11c3ea7c9d", SearchHost),
        ["6-Explorer/Start-Menu-Alternative"] = new("f20c3e33ebebc354", () =>
        {
            var exe = Path.Combine(Environment.GetEnvironmentVariable("ProgramFiles") ?? "", "Open-Shell", "StartMenu.exe");
            return OnOff(File.Exists(exe) || Directory.Exists(exe));
        }),
        ["6-Explorer/This-PC-On-Desktop"] = new("17060b8d2e8ec174", () => OnOff(Eq(V(DesktopIcons, "{20D04FE0-3AEA-1069-A2D8-08002B30309D}", 1), 0))),
        ["6-Explorer/Web-Search-In-Start"] = new("e4c1165eee71dff7", () =>
            OnOff(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer", "DisableSearchBoxSuggestions"), 1)
                || Eq(N(@"HKCU\Software\Policies\Microsoft\Windows\Explorer", "DisableSearchBoxSuggestions"), 1))),

        ["7-Windows/Accent-Title-Bars"] = new("eb5226c924623fab", () => OnOff(Eq(V(Personalize, "ColorPrevalence", 0), 1))),
        ["7-Windows/Animations"] = new("b42b5f039d5c1251", () => OnOff(Eq(V(@"HKCU\Control Panel\Desktop\WindowMetrics", "MinAnimate", "1"), "1"))),
        ["7-Windows/Dark-Mode"] = new("58809734b2ad8fc0", () => OnOff(Eq(V(Personalize, "AppsUseLightTheme", 1), 0))),
        ["7-Windows/NumLock-On-Startup"] = new("344286ef0574715a", () =>
        {
            long.TryParse(PsString(V(@"HKCU\Control Panel\Keyboard", "InitialKeyboardIndicators", "0")), NumberStyles.Integer, CultureInfo.CurrentCulture, out var n);
            return OnOff((n & 2) == 2);
        }),
        ["7-Windows/Snap-Layouts"] = new("2b043c47739a5b64", () => OnOff(Ne(V(Adv, "EnableSnapAssistFlyout", 1), 0))),
        ["7-Windows/Sticky-Keys-Prompt"] = new("fac7c762182e0c08", () =>
            OnOff(PsString(V(@"HKCU\Control Panel\Accessibility\StickyKeys", "Flags", "510")).Equals("506", StringComparison.OrdinalIgnoreCase))),
        ["7-Windows/Transparency"] = new("a2b3b989632f2169", () => OnOff(Eq(V(Personalize, "EnableTransparency", 1), 1))),
        ["7-Windows/Verbose-Logon-Messages"] = new("4365fe7fa7c5dfc2", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System", "VerboseStatus", 0), 1))),

        ["8-Privacy/Activity-History"] = new("393ff9d532cdbbcc", () =>
            OnOff(KeyExists(SysPolicy) && (Eq(V(SysPolicy, "EnableActivityFeed"), 0) || Eq(V(SysPolicy, "PublishUserActivities"), 0)))),
        ["8-Privacy/Advertising-ID"] = new("a476fe177cb8407d", () => OnOff(Eq(V(@"HKCU\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo", "Enabled", 1), 0))),
        ["8-Privacy/Cloud-Clipboard"] = new("1da4a31e5ab8a812", () => OnOff(Eq(N(SysPolicy, "AllowCrossDeviceClipboard"), 0))),
        ["8-Privacy/Cortana"] = new("10380d2f2a245d21", () => OnOff(Eq(V(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search", "AllowCortana", 1), 0))),
        ["8-Privacy/Feedback-Requests"] = new("4842212c6fbc7eb7", () => OnOff(Eq(V(@"HKCU\Software\Microsoft\Siuf\Rules", "NumberOfSIUFInPeriod"), 0))),
        ["8-Privacy/Input-Personalization"] = new("21a4f1cd223fd37f", () =>
            OnOff(Eq(V(@"HKCU\Software\Microsoft\InputPersonalization", "RestrictImplicitInkCollection"), 1))),
        ["8-Privacy/Location"] = new("c9c60faf1eef0d7b", () => OnOff(Eq(V(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors", "DisableLocation", 0), 1))),
        ["8-Privacy/Online-Speech"] = new("96baa6e3edb282f5", () =>
            OnOff(Eq(V(@"HKCU\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy", "HasAccepted"), 0))),
        ["8-Privacy/SmartScreen"] = new("cdcf4b0a326ad6dd", () =>
        {
            var dbg = PsString(N(@"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\smartscreen.exe", "Debugger", ""));
            return OnOff(!(Eq(N(SysPolicy, "EnableSmartScreen"), 0) || dbg.Contains("taskkill", StringComparison.OrdinalIgnoreCase)));
        }),
        ["8-Privacy/Tailored-Experiences"] = new("48208053e2cd7264", () =>
            OnOff(Eq(V(@"HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy", "TailoredExperiencesWithDiagnosticDataEnabled", 1), 0))),
        ["8-Privacy/Windows-AI"] = new("d3ba5e6fec6accba", () => OnOff(Eq(N(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI", "DisableAIDataAnalysis"), 1))),

        ["9-Telemetry/Clean-Hosts-File"] = new("eaa969fde4213bff", () =>
        {
            string c;
            try { c = File.ReadAllText(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), @"System32\drivers\etc\hosts")); }
            catch { c = ""; }
            return OnOff(!c.Contains("0.0.0.0", StringComparison.Ordinal));
        }),
        ["9-Telemetry/Dev-Telemetry-Opt-Out"] = new("97cc492fac4dc264", () =>
            OnOff(Eq(Environment.GetEnvironmentVariable("DOTNET_CLI_TELEMETRY_OPTOUT", EnvironmentVariableTarget.Machine), "1"))),
        ["9-Telemetry/Telemetry-Blocker"] = new("dbd49757231c4bee", () =>
            OnOff(Eq(V(@"HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection", "AllowTelemetry"), 0))),

        ["Extras/RTC-In-UTC"] = new("de9cdb4e72cf3c49", () =>
            OnOff(Eq(N(@"HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation", "RealTimeIsUniversal"), 1))),
    };

    private static readonly HashSet<string> _warned = new();

    public static bool CanRead(TweakItem t) => Lookup(t) != null;

    public static bool IsSlow(TweakItem t) => Lookup(t)?.Slow == true;

    public static string? Read(TweakItem t)
    {
        var r = Lookup(t);
        if (r == null) return null;
        try
        {
            var v = r.Read();
            return v == null ? null : Regex.Replace(v.Trim(), @"\s+", " ");
        }
        catch (Exception ex)
        {
            LogService.Warn($"Status of {t.Title} could not be read natively: {ex.Message}");
            return null;
        }
    }

    private static Reader? Lookup(TweakItem t)
    {
        if (!Readers.TryGetValue(t.Id, out var r)) return null;
        var hash = Catalog.StatusHashOf(t);
        if (r.Hash.Length > 0 && !string.Equals(r.Hash, hash, StringComparison.OrdinalIgnoreCase))
        {
            lock (_warned)
                if (_warned.Add(t.Id)) LogService.Info($"Status of {t.Title}: its Status check changed (fingerprint {hash}), so the script reads it until NativeStatus is updated.");
            return null;
        }
        return r;
    }

    private static string OnOff(bool on) => on ? "on" : "off";
    private static string ServiceOn(string name) => OnOff(IntOrNull(N(@"HKLM\SYSTEM\CurrentControlSet\Services\" + name, "Start")) is int v && v != 4);
    private static string AppInstalled(string app) => OnOff(File.Exists(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "ReimaginedOS", "Apps", $"reimaginedos_{app}.exe")));

    private static RegistryKey? Open(string path)
    {
        var i = path.IndexOf('\\');
        var hive = path[..i] switch
        {
            "HKLM" => Registry.LocalMachine,
            "HKCU" => Registry.CurrentUser,
            "HKU" => Registry.Users,
            _ => throw new ArgumentException(path),
        };
        try { return hive.OpenSubKey(path[(i + 1)..], false); }
        catch { return null; }
    }

    private static bool KeyExists(string path)
    {
        using var k = Open(path);
        return k != null;
    }

    private static object? V(string key, string name, object? keyMissing = null)
    {
        using var k = Open(key);
        if (k == null) return keyMissing;
        try { return k.GetValue(name); }
        catch { return null; }
    }

    private static object? N(string key, string name, object? missing = null)
    {
        using var k = Open(key);
        if (k == null) return missing;
        try { return k.GetValue(name) ?? missing; }
        catch { return missing; }
    }

    private static bool Truthy(object? v) => v switch
    {
        null => false,
        bool b => b,
        string s => s.Length > 0,
        int i => i != 0,
        long l => l != 0,
        byte b => b != 0,
        _ => true,
    };

    private static bool ScalarEq(object? l, object r)
    {
        if (l == null) return false;
        if (l is string ls) return string.Equals(ls, Convert.ToString(r, CultureInfo.InvariantCulture), StringComparison.InvariantCultureIgnoreCase);
        if (l is int or long or byte)
        {
            var lv = Convert.ToInt64(l, CultureInfo.InvariantCulture);
            if (r is string rs) return long.TryParse(rs, NumberStyles.Integer, CultureInfo.InvariantCulture, out var rv) && rv == lv;
            return lv == Convert.ToInt64(r, CultureInfo.InvariantCulture);
        }
        return string.Equals(Convert.ToString(l, CultureInfo.InvariantCulture), Convert.ToString(r, CultureInfo.InvariantCulture), StringComparison.InvariantCultureIgnoreCase);
    }

    private static bool Filter(object? l, object r, bool want)
    {
        if (l is IEnumerable e && l is not string)
        {
            var hits = e.Cast<object?>().Where(x => ScalarEq(x, r) == want).ToList();
            return hits.Count switch { 0 => false, 1 => Truthy(hits[0]), _ => true };
        }
        if (l == null) return !want;
        return ScalarEq(l, r) == want;
    }

    private static bool Eq(object? l, object r) => Filter(l, r, true);

    private static bool Ne(object? l, object r) => Filter(l, r, false);

    private static bool Ge(object? l, long r)
    {
        if (l is int or long or byte) return Convert.ToInt64(l, CultureInfo.InvariantCulture) >= r;
        if (l is string s) return string.Compare(s, r.ToString(CultureInfo.InvariantCulture), StringComparison.InvariantCultureIgnoreCase) >= 0;
        return false;
    }

    private static string PsString(object? v) => v switch
    {
        null => "",
        string s => s,
        IEnumerable e => string.Join(" ", e.Cast<object?>().Select(x => Convert.ToString(x, CultureInfo.InvariantCulture))),
        _ => Convert.ToString(v, CultureInfo.InvariantCulture) ?? "",
    };

    private static int? IntOrNull(object? v)
    {
        switch (v)
        {
            case int i: return i;
            case long l when l is >= int.MinValue and <= int.MaxValue: return (int)l;
            case string s:
                s = s.Trim();
                if (int.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out var d)) return d;
                if (s.StartsWith("0x", StringComparison.OrdinalIgnoreCase) && int.TryParse(s[2..], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var h)) return h;
                return null;
            default: return null;
        }
    }

    private static int ToInt(object? v) => IntOrNull(v) ?? 0;

    private static IEnumerable<string> SubKeys(string path, string pattern)
    {
        using var k = Open(path);
        if (k == null) return Array.Empty<string>();
        string[] names;
        try { names = k.GetSubKeyNames(); } catch { return Array.Empty<string>(); }
        return names.Where(n => Regex.IsMatch(n, pattern)).Select(n => path + "\\" + n).ToList();
    }

    private static IEnumerable<string> WiredNics(bool allowEmptyId)
    {
        foreach (var k in SubKeys(NicClass, @"^\d{4}$"))
        {
            var dd = PsString(V(k, "DriverDesc"));
            var cid = PsString(V(k, "ComponentId"));
            if (dd.Length == 0 || Regex.IsMatch(dd, NicSkip, RegexOptions.IgnoreCase)) continue;
            if (!allowEmptyId && cid.Length == 0) continue;
            if (Regex.IsMatch(cid, @"^(ROOT|SWD)\\", RegexOptions.IgnoreCase) || Regex.IsMatch(cid, "^ms_", RegexOptions.IgnoreCase)) continue;
            yield return k;
        }
    }

    private static string AmdGpu()
    {
        var targets = SubKeys(DisplayClass, @"^\d{4,5}$")
            .Where(k =>
            {
                var desc = PsString(V(k, "DriverDesc"));
                return Regex.IsMatch(desc, "Radeon|AMD All-in-1|AMD FirePro|AMD Instinct", RegexOptions.IgnoreCase)
                    && !Regex.IsMatch(desc, "Microsoft Basic Display|BasicDisplay", RegexOptions.IgnoreCase);
            }).ToList();
        var on = targets.Count > 0 && targets.All(k => !Ne(V(k, "DisableDynamicPstate"), 1) && !Ne(V(k, "PP_Force3DPerformanceMode"), 1));
        return OnOff(on);
    }

    private static string PerGameBoost()
    {
        var store = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "ReimaginedOS", "per-game-boost.json");
        if (!File.Exists(store)) return "off";
        try
        {
            var text = File.ReadAllText(store);
            if (text.Length == 0) return "off";
            using var _ = JsonDocument.Parse(text);
            return "on";
        }
        catch { return "off"; }
    }

    private static string SearchHost()
    {
        var apps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "SystemApps");
        try
        {
            return OnOff(Directory.EnumerateDirectories(apps, "MicrosoftWindows.Client.CBS_*")
                .Any(d => File.Exists(Path.Combine(d, "SearchHost.exe")) || Directory.Exists(Path.Combine(d, "SearchHost.exe"))));
        }
        catch { return "off"; }
    }

    [DllImport("powrprof.dll")] private static extern uint PowerGetActiveScheme(IntPtr root, out IntPtr scheme);
    [DllImport("powrprof.dll")] private static extern uint PowerReadACValueIndex(IntPtr root, ref Guid scheme, ref Guid sub, ref Guid setting, out uint value);
    [DllImport("kernel32.dll")] private static extern IntPtr LocalFree(IntPtr p);

    private static string PowerIs(Guid setting, uint on)
    {
        if (PowerGetActiveScheme(IntPtr.Zero, out var p) != 0 || p == IntPtr.Zero) return "unknown";
        try
        {
            var scheme = Marshal.PtrToStructure<Guid>(p);
            var sub = SubProcessor;
            return PowerReadACValueIndex(IntPtr.Zero, ref scheme, ref sub, ref setting, out var v) != 0 ? "unknown" : OnOff(v == on);
        }
        finally { LocalFree(p); }
    }

    private static string? BcdLine(string pattern)
    {
        var exe = Path.Combine(Environment.SystemDirectory, "bcdedit.exe");
        var psi = new ProcessStartInfo(exe, "/enum {current}")
        {
            UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
        };
        try
        {
            using var p = Process.Start(psi)!;
            var err = p.StandardError.ReadToEndAsync();
            var output = p.StandardOutput.ReadToEnd();
            if (!p.WaitForExit(15_000)) { try { p.Kill(); } catch { } return null; }
            _ = err.Result;
            return output.Split('\n').Select(l => l.TrimEnd('\r')).FirstOrDefault(l => Regex.IsMatch(l, pattern, RegexOptions.IgnoreCase))?.Trim();
        }
        catch { return null; }
    }

    // null = could not be read: the caller asks the script instead of guessing
    private static string? MemoryCompression()
    {
        try
        {
            using var cls = new ManagementClass(@"root\Microsoft\Windows\PS_MMAgent", "PS_MMAgent", null);
            using var res = cls.InvokeMethod("Get", null, null);
            if (res?["CmdletOutput"] is ManagementBaseObject o) return OnOff(Truthy(o["MemoryCompression"]));
            return null;
        }
        catch (Exception ex) { LogService.Warn("Memory compression could not be read natively: " + ex.Message); return null; }
    }

    // only the block the tweak sets, like the script: without it SMBv1 depends on the optional feature
    private static string Smb1() =>
        OnOff(Eq(N(@"HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters", "SMB1"), 0));

    private static readonly string[] TeredoTypes = { "Default", "Relay", "Client", "Server", "Disabled", "Automatic", "Enterpriseclient", "Natawareclient" };

    private static string Teredo()
    {
        string t = "";
        try
        {
            using var s = new ManagementObjectSearcher(@"root\StandardCimv2", "SELECT Type FROM MSFT_NetTeredoConfiguration");
            var types = new List<string>();
            foreach (ManagementObject o in s.Get())
                using (o)
                {
                    var n = Convert.ToInt32(o["Type"], CultureInfo.InvariantCulture);
                    types.Add(n >= 0 && n < TeredoTypes.Length ? TeredoTypes[n] : n.ToString(CultureInfo.InvariantCulture));
                }
            t = string.Join(" ", types);
        }
        catch { }
        if (t.Length == 0)
        {
            try
            {
                var psi = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "netsh.exe"), "interface teredo show state")
                {
                    UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true,
                };
                using var p = Process.Start(psi)!;
                var err = p.StandardError.ReadToEndAsync();
                var output = p.StandardOutput.ReadToEnd();
                p.WaitForExit(15_000);
                _ = err.Result;
                if (output.Contains("disabled", StringComparison.OrdinalIgnoreCase)) t = "Disabled";
            }
            catch { }
        }
        return OnOff(t.Equals("Disabled", StringComparison.InvariantCultureIgnoreCase));
    }

    [DllImport("dismapi.dll")] private static extern int DismInitialize(int logLevel, [MarshalAs(UnmanagedType.LPWStr)] string? logFile, [MarshalAs(UnmanagedType.LPWStr)] string? scratch);
    [DllImport("dismapi.dll")] private static extern int DismShutdown();
    [DllImport("dismapi.dll")] private static extern int DismOpenSession([MarshalAs(UnmanagedType.LPWStr)] string image, [MarshalAs(UnmanagedType.LPWStr)] string? windowsDir, [MarshalAs(UnmanagedType.LPWStr)] string? systemDrive, out uint session);
    [DllImport("dismapi.dll")] private static extern int DismCloseSession(uint session);
    [DllImport("dismapi.dll")] private static extern int DismGetReservedStorageState(uint session, out uint state);

    private const string DismOnlineImage = "DISM_{53BFAE52-B167-4E2F-A258-0A37B57FF845}";
    private static readonly object _dism = new();

    private static string? ReservedStorage()
    {
        if (!Elevation.IsAdmin) return "off";
        lock (_dism)
        {
            if (DismInitialize(0, null, null) < 0) return null;
            try
            {
                if (DismOpenSession(DismOnlineImage, null, null, out var session) < 0) return null;
                try
                {
                    if (DismGetReservedStorageState(session, out var state) < 0) return null;
                    return state switch { 0 => "on", 1 => "off", _ => null };
                }
                finally { DismCloseSession(session); }
            }
            finally { DismShutdown(); }
        }
    }
}
