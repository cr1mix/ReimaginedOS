ReimaginedOS Apps - Copyright (C) ReimaginedOS and cr1mix - GPLv3 or later (LICENSE.txt)

Notepad, Calculator, Image Viewer, Task Manager and Snip: small programs written in Rust with Slint, drawn by the
processor (no GPU needed). They are optional: the wizard asks for each one, and the ToolBox installs or removes them.

  common          shared code (window style, dialogs, icons, settings)
  ui-kit          colors, controls and icons (Material Symbols Rounded, Apache-2.0)
  build-support   icon and version information for the .exe files
  notepad, calc, viewer, taskmgr, snip    the apps

Build (Windows 10 or 11, 64-bit)
  1. Install Rust from https://rustup.rs (stable, x86_64-pc-windows-msvc).
  2. Install the Visual Studio C++ build tools with a Windows SDK.
  3. In this folder run:
       powershell -ExecutionPolicy Bypass -File Build-Apps.ps1
     The exact package versions come from Cargo.lock. The result is
     Executables\ReimaginedOS ToolBox\Apps\apps.zip. The build folder "target" can be deleted afterwards.
     Publish the ToolBox first: publishing into a cleared folder removes apps.zip.

The programs contain third-party packages: THIRD-PARTY-LICENSES.txt lists each one with its license.
