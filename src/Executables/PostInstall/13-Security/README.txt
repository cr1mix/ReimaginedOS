 ██╗██████╗     ███████╗███████╗ ██████╗██╗   ██╗██████╗ ██╗████████╗██╗   ██╗
███║╚════██╗    ██╔════╝██╔════╝██╔════╝██║   ██║██╔══██╗██║╚══██╔══╝╚██╗ ██╔╝
╚██║ █████╔╝    ███████╗█████╗  ██║     ██║   ██║██████╔╝██║   ██║    ╚████╔╝
 ██║ ╚═══██╗    ╚════██║██╔══╝  ██║     ██║   ██║██╔══██╗██║   ██║     ╚██╔╝
 ██║██████╔╝    ███████║███████╗╚██████╗╚██████╔╝██║  ██║██║   ██║      ██║
 ╚═╝╚═════╝     ╚══════╝╚══════╝ ╚═════╝ ╚═════╝ ╚═╝  ╚═╝╚═╝   ╚═╝      ╚═╝


﻿ReimaginedOS PostInstall - 13-Security (Security)
========================================

Each subfolder is one feature. Open it and run the .cmd:
  *-Enable.cmd  apply the tweak
  *-Disable.cmd  revert to Windows default
  *-Run.cmd      one-shot action (no revert)

Subfolders:
  [Anticheat-Fix]  Anticheat-Fix-Run.cmd, Anticheat-Fix.ps1
  [Defender]  Defender-Disable.cmd, Defender-Disable.ps1, Defender-Enable.cmd, Defender-Enable.ps1
  [Defender-Delete]  Defender-Delete.cmd, Defender-Delete.ps1, LICENSE-NSudo.txt, NSudoLC.exe
  [Defender-Restore]  Defender-Restore.cmd, Defender-Restore.ps1
  [DEP-NX-Default]  DEP-NX-Default-Run.cmd, DEP-NX-Default.ps1
  [DEP-NX-OptIn]  DEP-NX-OptIn-Run.cmd, DEP-NX-OptIn.ps1
  [VBS-Off]  VBS-Off-Run.cmd, VBS-Off.ps1
  [VBS-On]  VBS-On-Run.cmd, VBS-On.ps1

Everything self-elevates to Administrator. Run one thing at a time.
