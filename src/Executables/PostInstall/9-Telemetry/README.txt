 █████╗     ████████╗███████╗██╗     ███████╗███╗   ███╗███████╗████████╗██████╗ ██╗   ██╗
██╔══██╗    ╚══██╔══╝██╔════╝██║     ██╔════╝████╗ ████║██╔════╝╚══██╔══╝██╔══██╗╚██╗ ██╔╝
╚██████║       ██║   █████╗  ██║     █████╗  ██╔████╔██║█████╗     ██║   ██████╔╝ ╚████╔╝
 ╚═══██║       ██║   ██╔══╝  ██║     ██╔══╝  ██║╚██╔╝██║██╔══╝     ██║   ██╔══██╗  ╚██╔╝
 █████╔╝       ██║   ███████╗███████╗███████╗██║ ╚═╝ ██║███████╗   ██║   ██║  ██║   ██║
 ╚════╝        ╚═╝   ╚══════╝╚══════╝╚══════╝╚═╝     ╚═╝╚══════╝   ╚═╝   ╚═╝  ╚═╝   ╚═╝


﻿ReimaginedOS PostInstall - 9-Telemetry (Telemetry)
========================================

Each subfolder is one feature. Open it and run the .cmd:
  *-Enable.cmd  apply the tweak
  *-Disable.cmd  revert to Windows default
  *-Run.cmd      one-shot action (no revert)

Subfolders:
  [Clean-Hosts-File]  Clean-Hosts-File-Disable.cmd, Clean-Hosts-File-Enable.cmd, Clean-Hosts-File.ps1
  [Dev-Telemetry-Opt-Out]  Dev-Telemetry-Opt-Out-Disable.cmd, Dev-Telemetry-Opt-Out-Enable.cmd, Dev-Telemetry-Opt-Out.ps1
  [Telemetry-Blocker]  Telemetry-Blocker-Disable.cmd, Telemetry-Blocker-Enable.cmd, Telemetry-Blocker.ps1

Everything self-elevates to Administrator. Run one thing at a time.
