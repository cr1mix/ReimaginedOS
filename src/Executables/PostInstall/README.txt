██████╗  ██████╗ ███████╗████████╗██╗███╗   ██╗███████╗████████╗ █████╗ ██╗     ██╗
██╔══██╗██╔═══██╗██╔════╝╚══██╔══╝██║████╗  ██║██╔════╝╚══██╔══╝██╔══██╗██║     ██║
██████╔╝██║   ██║███████╗   ██║   ██║██╔██╗ ██║███████╗   ██║   ███████║██║     ██║
██╔═══╝ ██║   ██║╚════██║   ██║   ██║██║╚██╗██║╚════██║   ██║   ██╔══██║██║     ██║
██║     ╚██████╔╝███████║   ██║   ██║██║ ╚████║███████║   ██║   ██║  ██║███████╗███████╗
╚═╝      ╚═════╝ ╚══════╝   ╚═╝   ╚═╝╚═╝  ╚═══╝╚══════╝   ╚═╝   ╚═╝  ╚═╝╚══════╝╚══════╝


ReimaginedOS PostInstall
=======================
The easy way: open the ReimaginedOS ToolBox (desktop / Start menu). It runs
these same scripts with live on/off status, search, profiles and a log.

This folder is the no-GUI fallback: every playbook toggle as a runnable
script. Each numbered folder has its own README.txt listing what is inside.

Entry points (this folder):
- Start-Here.cmd    Main menu - picks a section to open
- Status-All.ps1    Read-only status of every toggle (same detection as the playbook)

How to use:
- Open a folder, double-click a .cmd (they self-elevate to Administrator).
- Enable/On applies, Disable/Off reverts. Nothing is one-way except
  Defender-Delete (needs a Windows reinstall to undo).
- Service-Presets (in 12-Services) applies a whole tier at once:
  Light, Balanced, Extreme or Baremetal - same lists the playbook uses.
  Baremetal is not for beginners; a lighter tier goes back.
- Guides holds links to free tuning and measuring tools.
- 16-Apps installs, restores and removes apps, debloats browsers
  (enterprise policies) and cleans app caches.
- Repair-Power-Plan is for an Intel CPU stuck at its base clock after
  ReimaginedOS 0.2.0: it puts the earlier power plan back and measures.
- Repair-Tuning undoes the performance tuning and the hardware
  auto-tune from the snapshots taken before they ran;
  Repair-Stability puts display, Wi-Fi, sensor, font and network
  services back to their Windows defaults.

Overclocking and undervolting live in 1-CPU and the Guides folder.
Change one thing at a time, stress-test, watch temperatures.
