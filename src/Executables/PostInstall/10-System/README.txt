 ██╗ ██████╗     ███████╗██╗   ██╗███████╗████████╗███████╗███╗   ███╗
███║██╔═████╗    ██╔════╝╚██╗ ██╔╝██╔════╝╚══██╔══╝██╔════╝████╗ ████║
╚██║██║██╔██║    ███████╗ ╚████╔╝ ███████╗   ██║   █████╗  ██╔████╔██║
 ██║████╔╝██║    ╚════██║  ╚██╔╝  ╚════██║   ██║   ██╔══╝  ██║╚██╔╝██║
 ██║╚██████╔╝    ███████║   ██║   ███████║   ██║   ███████╗██║ ╚═╝ ██║
 ╚═╝ ╚═════╝     ╚══════╝   ╚═╝   ╚══════╝   ╚═╝   ╚══════╝╚═╝     ╚═╝


﻿ReimaginedOS PostInstall - 10-System (System)
========================================

Each subfolder is one feature. Open it and run the .cmd:
  *-Enable.cmd  apply the tweak
  *-Disable.cmd  revert to Windows default
  *-Run.cmd      one-shot action (no revert)

Subfolders:
  [Automatic-Maintenance]  Automatic-Maintenance-Disable.cmd, Automatic-Maintenance-Enable.cmd, Automatic-Maintenance.ps1
  [BITS]  BITS-Disable.cmd, BITS-Enable.cmd, BITS.ps1
  [DEP-Policy]  DEP-Policy-AlwaysOff.cmd, DEP-Policy-AlwaysOn.cmd, DEP-Policy-OptIn.cmd, DEP-Policy.ps1
  [Error-Reporting]  Error-Reporting-Disable.cmd, Error-Reporting-Enable.cmd, Error-Reporting.ps1
  [Extra-Scheduled-Tasks]  Extra-Scheduled-Tasks-Disable.cmd, Extra-Scheduled-Tasks-Enable.cmd, Extra-Scheduled-Tasks.ps1
  [Fast-Startup]  Fast-Startup-Disable.cmd, Fast-Startup-Enable.cmd, Fast-Startup.ps1
  [Hibernate]  Hibernate-Disable.cmd, Hibernate-Enable.cmd, Hibernate.ps1
  [Memory-Compression]  Memory-Compression-Disable.cmd, Memory-Compression-Enable.cmd, Memory-Compression.ps1
  [Reserved-Storage]  Reserved-Storage-Disable.cmd, Reserved-Storage-Enable.cmd, Reserved-Storage.ps1
  [Restore-Point]  Create-Run.cmd, Disable-Run.cmd, Open-Run.cmd, Restore-Point.ps1
  [Safe-Mode]  Safe-Mode-Minimal.cmd, Safe-Mode-Network.cmd, Safe-Mode-Normal.cmd, Safe-Mode.ps1
  [Start-Suggestions]  Start-Suggestions-Disable.cmd, Start-Suggestions-Enable.cmd, Start-Suggestions.ps1
  [Suggested-App-Installs]  Suggested-App-Installs-Disable.cmd, Suggested-App-Installs-Enable.cmd, Suggested-App-Installs.ps1
  [SvcHost-Default]  SvcHost-Default-Restore.cmd, SvcHost-Default.ps1

Everything self-elevates to Administrator. Run one thing at a time.
