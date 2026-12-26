ReimaginedOS - custom tools source code
========================================
This playbook: https://github.com/cr1mix/ReimaginedOS

Every project below is GPLv3 (Copyright (C) ReimaginedOS and cr1mix):
each source file carries the header, each folder its LICENSE.txt,
full text in the playbook root LICENSE.txt.

Clean, publishable sources (build with: dotnet publish -c Release -r win-x64):
  ReimaginedOS Timer\        - high-resolution timer tool (NativeAOT).
                               Ships as PostInstall\1-CPU\Timer-Resolution\ReimaginedOSTimer.exe
  ReimaginedOS Sleep Check\  - sleep-state checker (NativeAOT).
                               Ships as PostInstall\1-CPU\Timer-Resolution\ReimaginedOSSleepCheck.exe

  ReimaginedOS ToolBox\      - native WinUI 3 ToolBox (self-contained, see toolbox.txt).
                               Ships as Executables\ReimaginedOS ToolBox\reimaginedos_toolbox.exe

  ReimaginedOS Apps\         - Notepad, Calculator, Image Viewer, Task Manager and Snip
                               (Rust + Slint, see its README.txt; build with Build-Apps.ps1).
                               Ships as Executables\ReimaginedOS ToolBox\Apps\apps.zip

Third-party packages inside the apps: ReimaginedOS Apps\THIRD-PARTY-LICENSES.txt.

  toolbox.txt  - how to build the ToolBox and what it does.
