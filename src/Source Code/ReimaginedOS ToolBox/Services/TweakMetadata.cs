// ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
using System;
using System.Collections.Generic;
using System.IO;
using ReimaginedOS.ToolBox.Models;

namespace ReimaginedOS.ToolBox.Services;

public static class TweakMetadata
{
    private sealed record M(string Desc, Risk Risk = Risk.Low, bool Reboot = false, string Ac = "", params string[] Tags);

    private const string AcBreaks = "Kernel anticheats (EA Javelin, Vanguard, FACEIT) refuse to start with this applied.";

    private static readonly Dictionary<string, M> Map = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Background-Apps"] = new("Lets Store apps run in the background (Windows default). Off sets the LetAppsRunInBackground policy that the install uses.", Tags: new[] { "battery", "ram" }),
        ["Core-Parking"] = new("Keeps every CPU core unparked in the active power plan (lower latency, more idle power). Refused on a 7900X3D, 7950X3D, 9900X3D or 9950X3D: their AMD driver parks the non-cache cores to keep games on the 3D V-Cache.", Risk.Medium),
        ["CPU-Boost"] = new("Processor performance boost mode in the active power plan."),
        ["Cpu-Idle-States"] = new("Disables CPU idle C-states. Lowest latency, but the CPU never rests: much higher temperatures and power draw. Desktops only.", Risk.High),
        ["Downfall-Mitigation"] = new("Turns off the Intel Downfall (GDS) microcode mitigation. Faster AVX workloads, weaker security.", Risk.High, true),
        ["NVMe-Performance"] = new("Keeps NVMe drives out of idle power states."),
        ["Power-Throttling"] = new("Disables Windows power throttling of background processes."),
        ["Spectre-Mitigations"] = new("Turns off Spectre/Meltdown kernel mitigations (FeatureSettingsOverride). A few % in CPU-bound games, real security cost.", Risk.High, true),
        ["Timer-Resolution"] = new("Holds a 0.5 ms global timer resolution while gaming (ReimaginedOSTimer). Costs some idle power.", Tags: new[] { "latency" }),
        ["AMD-Profile"] = new("Desktop Radeon tuning: no dynamic clock drops, no ULPS or DMA power gating, 3D performance mode, Radeon Boost and Chill off. More idle power and heat. Off puts back the exact values saved before. Refused on laptops.", Risk.Medium, true),
        ["Gpu-Scheduling"] = new("Hardware-accelerated GPU scheduling (HAGS). Needed by DLSS Frame Generation.", Reboot: true),
        ["Gpu-Timeout"] = new("Raises the GPU TDR timeout so long shader compiles do not reset the driver. Can hide a real GPU hang.", Risk.Medium, true),
        ["Multi-Plane-Overlay"] = new("Disables Multi-Plane Overlay. Fixes flicker/stutter on some NVIDIA setups, can raise latency on others.", Risk.Medium, true),
        ["Nvidia-Control-Panel"] = new("Repairs a missing or broken NVIDIA Control Panel."),
        ["Nvidia-Profile"] = new("Imports the ReimaginedOS NVIDIA driver profile with nvidiaProfileInspector (desktop or laptop variant)."),
        ["Nvidia-Telemetry"] = new("Blocks NVIDIA driver telemetry tasks and services.", Tags: new[] { "privacy" }),
        ["Shader-Cleanup"] = new("Weekly scheduled task that clears DirectX / NVIDIA / AMD shader caches. Games recompile shaders afterwards and stutter for a while: only use it to free disk space or fix a broken cache.", Risk.Medium),
        ["Fullscreen-Optimizations"] = new("Forces legacy exclusive fullscreen in DX9-11 games. Latency is about the same as fullscreen optimizations on Windows 11, but Alt+Tab goes black for a few seconds.", Risk.Medium),
        ["Game-DVR"] = new("Turns off Game Bar background recording (AllowGameDVR policy and capture settings)."),
        ["Game-Mode"] = new("Windows Game Mode."),
        ["Games-Task-Priority"] = new("MMCSS 'Games' task scheduling category High (stock Windows: Medium)."),
        ["Input-Latency-Pack"] = new("Turns off power saving on wired network adapters and USB devices (selective suspend). The previous values are saved and restored on Off. Costs battery on laptops."),
        ["Per-Game-Boost"] = new("Finds installed games (Steam libraries on every drive, Epic, Riot, Battle.net, EA, Ubisoft, Xbox) and runs each on the high-performance GPU with High CPU priority. Only adds values you have not set yourself; Off removes exactly those. Turn it on again after installing new games.", Risk.Low, false, "", "games", "gpu", "priority", "laptop"),
        ["Pointer-Precision"] = new("Enhance pointer precision (mouse acceleration)."),
        ["System-Responsiveness-10"] = new("MMCSS SystemResponsiveness = 10 (more CPU for multimedia/games)."),
        ["Typing-Insights"] = new("Typing insights and prediction data collection."),
        ["Delivery-Optimization-P2P"] = new("Windows Update peer-to-peer delivery from PCs on your local network (Windows default). Off downloads from Microsoft only."),
        ["ICMP-Redirect"] = new("Accepting ICMP redirects (off = harder to hijack routes)."),
        ["LMHOSTS-Lookup"] = new("NetBIOS LMHOSTS lookup."),
        ["NIC-Green-Ethernet"] = new("Disables Green Ethernet / EEE power saving on wired adapters."),
        ["Prefer-IPv4"] = new("Prefers IPv4 over IPv6 (IPv6 stays enabled)."),
        ["Repair-Network"] = new("Resets Winsock, TCP/IP and DNS cache - fixes most 'no internet' issues after tweaking.", Reboot: true),
        ["SMBv1"] = new("SMBv1 protocol state. Keep SMBv1 off unless an old NAS needs it.", Risk.Medium),
        ["Teredo"] = new("Teredo IPv6 tunnelling. Some Xbox / Game Pass titles need it for multiplayer."),
        ["Net-Revert"] = new("Reverts every network tweak to Windows defaults."),
        ["Centered-Taskbar"] = new("Taskbar alignment (centered / left)."),
        ["Chat-Button"] = new("Taskbar Chat / Teams button."),
        ["Combine-Taskbar-Buttons"] = new("Combine taskbar buttons."),
        ["Copilot-Button"] = new("Taskbar Copilot button."),
        ["Seconds-In-Clock"] = new("Seconds in the taskbar clock."),
        ["Task-View-Button"] = new("Taskbar Task View button."),
        ["Taskbar-End-Task"] = new("'End task' entry on taskbar right-click."),
        ["Taskbar-Search"] = new("Taskbar search box / icon."),
        ["Widgets-Button"] = new("Taskbar Widgets button."),
        ["Classic-Context-Menu"] = new("Windows 10 style right-click menu."),
        ["File-Extensions"] = new("Show file extensions."),
        ["Hidden-Files"] = new("Show hidden files."),
        ["Recycle-Bin-On-Desktop"] = new("Recycle Bin icon on the desktop."),
        ["SearchHost-Restore"] = new("Start/taskbar search host (SearchHost.exe). On = present, so typing in Start finds apps and files."),
        ["Start-Menu-Alternative"] = new("Installs Open-Shell 4.4.196 (classic Start menu); Off uninstalls it. Needs internet."),
        ["This-PC-On-Desktop"] = new("This PC icon on the desktop."),
        ["Web-Search-In-Start"] = new("Bing web results in Start search."),
        ["Accent-Title-Bars"] = new("Accent colour on title bars and window borders."),
        ["Animations"] = new("Window and taskbar animations."),
        ["Dark-Mode"] = new("Dark mode for apps and Windows."),
        ["NumLock-On-Startup"] = new("Num Lock already on when you sign in, also on the sign-in screen. Applies at next sign-in."),
        ["Snap-Layouts"] = new("Snap layouts flyout on the maximize button."),
        ["Sticky-Keys-Prompt"] = new("The 'press Shift 5 times' Sticky Keys prompt (annoying in games)."),
        ["Transparency"] = new("Transparency effects."),
        ["Verbose-Logon-Messages"] = new("Detailed status messages during sign-in / shutdown."),
        ["Activity-History"] = new("Activity history / Timeline collection."),
        ["Advertising-ID"] = new("Per-user advertising ID."),
        ["Cloud-Clipboard"] = new("Clipboard history sync across devices."),
        ["Windows-AI"] = new("Recall snapshots, Click to Do, Paint and Notepad AI and the Copilot sidebar off through their documented policies (Windows 11 24H2+)."),
        ["Cortana"] = new("Cortana and its search integration."),
        ["Feedback-Requests"] = new("Windows feedback prompts."),
        ["Input-Personalization"] = new("Inking & typing personalization (sends typing data)."),
        ["Location"] = new("Location services."),
        ["Online-Speech"] = new("Online speech recognition."),
        ["SmartScreen"] = new("SmartScreen app/file reputation checks. Turning it off removes a real download protection.", Risk.Medium),
        ["Tailored-Experiences"] = new("Tailored experiences with diagnostic data."),
        ["Clean-Hosts-File"] = new("Removes 0.0.0.0 blocks from the hosts file (they trip Defender and break some logins)."),
        ["Dev-Telemetry-Opt-Out"] = new(".NET CLI, PowerShell 7 and Visual Studio developer-prompt telemetry opt-out environment variables."),
        ["Telemetry-Blocker"] = new("AllowTelemetry policy 0 and the DiagTrack autologger off. Home/Pro treat 0 as Required (the lowest level they allow)."),
        ["BITS"] = new("Background Intelligent Transfer Service (Windows Update / Store downloads need it).", Risk.Medium),
        ["DEP-Policy"] = new("Data Execution Prevention boot policy. OptIn is the Windows default and anticheat-safe.", Risk.High, true, "AlwaysOff breaks every kernel anticheat - keep OptIn."),
        ["Error-Reporting"] = new("Windows Error Reporting."),
        ["Fast-Startup"] = new("Fast Startup (hybrid shutdown). Off = cleaner reboots and dual-boot safe."),
        ["Hibernate"] = new("Hibernation and hiberfil.sys. Laptops should keep it."),
        ["Memory-Compression"] = new("Memory compression. Keep it on with 8 GB RAM or less.", Reboot: true),
        ["Reserved-Storage"] = new("Reserved storage for updates (~7 GB)."),
        ["Safe-Mode"] = new("Boots into Safe Mode on the next restart (Normal returns to a normal boot).", Risk.High, true),
        ["Start-Suggestions"] = new("Suggestions, tips and account nags in Start, Settings, File Explorer (OneDrive ads) and the lock screen, plus the 'finish setting up your device' screen."),
        ["Suggested-App-Installs"] = new("Silent installs of suggested apps."),
        ["SvcHost-Default"] = new("Restores the default svchost split threshold."),
        ["Driver-Updates"] = new("Driver updates through Windows Update."),
        ["No-Forced-Update-Reboots"] = new("Blocks automatic restarts while you are signed in."),
        ["Store-Auto-Updates"] = new("Microsoft Store automatic app updates."),
        ["Update"] = new("Windows Update service and tasks. Disabled = no security patches; anticheats may need recent builds.", Risk.High, true),
        ["Update-Pause-2050"] = new("Pauses Windows Update until 2050 (Settings can resume it any time).", Risk.Medium),
        ["Bluetooth"] = new("Bluetooth stack services."),
        ["DiagTrack"] = new("Connected User Experiences and Telemetry service."),
        ["Hyper-V"] = new("Hyper-V services and the hypervisor. Disable breaks WSL2, Windows Sandbox, Memory integrity and Android apps.", Risk.Medium, true),
        ["Printing"] = new("Print spooler and printing services."),
        ["Proxy-VPN"] = new("Proxy auto-detect and VPN (RAS) services."),
        ["Remote-Desktop"] = new("Remote Desktop services."),
        ["Search"] = new("Windows Search indexer."),
        ["Service-Presets"] = new("Applies a whole service tier (Light / Balanced / Extreme). Extreme also turns off hosting file shares, Remote Desktop, SSTP VPN, Phone Link and smart cards.", Risk.High, true),
        ["SysMain"] = new("SysMain (Superfetch)."),
        ["Telephone"] = new("Telephony / phone services."),
        ["Wi-Fi"] = new("WLAN AutoConfig and wireless services.", Risk.Medium),
        ["Xbox"] = new("Xbox Live services (Game Pass titles need them)."),
        ["Anticheat-Fix"] = new("Restores boot-chain and kernel protection that kernel anticheats check: integrityservices, test signing, kernel debug, DEP, hypervisor, VBS opt-out, blanket exploit-protection-off.", Risk.Low, true, Tags: new[] { "ea", "javelin", "vanguard", "faceit", "anticheat" }),
        ["Defender"] = new("Turns Windows Defender off / back on. Turn off Tamper Protection first.", Risk.High, true),
        ["Defender-Delete"] = new("PERMANENTLY removes Windows Defender. Only a Windows reinstall brings it back.", Risk.Critical, true),
        ["Defender-Restore"] = new("Restores Defender after Defender-Delete or Disable: service keys, policies and binaries. Reboot afterwards.", Risk.Medium, true),
        ["DEP-NX-Default"] = new("Removes the DEP override (Windows default).", Reboot: true),
        ["DEP-NX-OptIn"] = new("DEP OptIn - Windows default, anticheat-safe.", Reboot: true),
        ["VBS-Off"] = new("Turns off virtualization-based security, Memory integrity and Credential Guard. A few % FPS on older CPUs.", Risk.High, true, "Fine for EA/Valorant; a few FACEIT/Vanguard setups on Windows 11 ask for Memory integrity."),
        ["VBS-On"] = new("Restores VBS / Memory integrity defaults and re-enables the hypervisor at boot.", Reboot: true),
        ["Preset-Background"] = new("Process priority for background work: long fixed CPU quanta (0x18, the 'Background services' option) and SystemResponsiveness 70."),
        ["Preset-Balanced"] = new("Process priority at the Windows client defaults (quantum 0x2, SystemResponsiveness 20)."),
        ["Preset-Default"] = new("Removes the process-priority overrides and puts the MMCSS Games task back to stock."),
        ["Preset-Gaming"] = new("SystemResponsiveness 10 and MMCSS Games task High for the foreground game."),
        ["NVME-Features"] = new("NVMe native driver feature flags (On/Off). Only for supported NVMe drives.", Risk.Medium, true),
        ["Browsers"] = new("Debloats a browser with its own enterprise policies (telemetry, sponsored content)."),
        ["Cleaners"] = new("Cleans Discord / Spotify / Steam caches and Discord autostart."),
        ["Repair-Stability"] = new("Fixes display, Wi-Fi, sensors, fonts and network after debloating: puts those services back to their Windows default start type and re-enables the network devices.", Reboot: true),
        ["Repair-Tuning"] = new("Undoes the performance tuning (power plan, core parking, timers, NIC and device power saving, MSI mode, boot timer settings, svchost split) using the snapshots taken before. Use it when the PC stutters, freezes, overheats or drains battery.", Risk.Medium, true),
        ["RTC-In-UTC"] = new("Stores the hardware clock in UTC. Only for dual-boot with Linux - on a Windows-only PC it makes the clock jump at boot and can break logins/anticheat auth.", Risk.Medium, true),
        ["Repair-Windows-Image"] = new("Runs DISM RestoreHealth then SFC /scannow (10-30 min, needs internet)."),
        ["Flush-DNS"] = new("Clears the DNS cache."),
        ["Restore-Default-Services"] = new("Re-imports the Windows default service start values saved before the playbook ran (C:\\ReimaginedOS-ServiceBackup).", Risk.Critical, true),
        ["Restart-To-UEFI"] = new("Restarts the PC (15 s warning) straight into UEFI/BIOS setup - where you turn on Secure Boot and TPM for Battlefield 6 / Valorant. Save your work first.", Risk.High, Tags: new[] { "secure boot", "bios" }),
        ["Create-Restore-Point"] = new("Creates a System Restore point now."),
    };

    public static void Apply(TweakItem t)
    {
        var key = Path.GetFileName(t.Folder);
        if (!Map.TryGetValue(key, out var m)) Map.TryGetValue(t.Title.Replace(' ', '-'), out m);
        if (m == null) { t.Description = ""; return; }
        t.Description = m.Desc;
        t.Risk = m.Risk;
        t.NeedsReboot = m.Reboot;
        t.AnticheatNote = m.Ac;
        t.Tags = m.Tags;
        t.Refresh();
    }
}
