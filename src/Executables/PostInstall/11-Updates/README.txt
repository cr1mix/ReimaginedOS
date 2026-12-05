 ██╗ ██╗    ██╗   ██╗██████╗ ██████╗  █████╗ ████████╗███████╗███████╗
███║███║    ██║   ██║██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██╔════╝██╔════╝
╚██║╚██║    ██║   ██║██████╔╝██║  ██║███████║   ██║   █████╗  ███████╗
 ██║ ██║    ██║   ██║██╔═══╝ ██║  ██║██╔══██║   ██║   ██╔══╝  ╚════██║
 ██║ ██║    ╚██████╔╝██║     ██████╔╝██║  ██║   ██║   ███████╗███████║
 ╚═╝ ╚═╝     ╚═════╝ ╚═╝     ╚═════╝ ╚═╝  ╚═╝   ╚═╝   ╚══════╝╚══════╝


﻿ReimaginedOS PostInstall - 11-Updates (Windows Update)
============================================

Each subfolder is one feature. Open it and run the .cmd:
  *-Enable.cmd  apply the tweak
  *-Disable.cmd  revert to Windows default
  *-Run.cmd      one-shot action (no revert)

Subfolders:
  [Driver-Updates]  Driver-Updates-Disable.cmd, Driver-Updates-Enable.cmd, Driver-Updates.ps1
  [No-Forced-Update-Reboots]  No-Forced-Update-Reboots-Disable.cmd, No-Forced-Update-Reboots-Enable.cmd, No-Forced-Update-Reboots.ps1
  [Store-Auto-Updates]  Store-Auto-Updates-Disable.cmd, Store-Auto-Updates-Enable.cmd, Store-Auto-Updates.ps1
  [Update]  Update-Disable.cmd, Update-Disable.ps1, Update-Enable.cmd, Update-Enable.ps1
  [Update-Pause-2050]  Update-Pause-2050.cmd, Update-Pause-2050.ps1

Everything self-elevates to Administrator. Run one thing at a time.
