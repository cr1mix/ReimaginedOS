<div align="center">
  <picture>
    <img src="https://github.com/cr1mix/ReimaginedOS/blob/main/banner.png?raw=true" alt="ReimaginedOS Banner" width="800" height="auto">
  </picture>

  <p>
    <a href="https://github.com/cr1mix/ReimaginedOS/releases">
      <img src="https://img.shields.io/badge/RELEASE-0.3V-E5484D?style=for-the-badge&logo=windows11&logoColor=white" alt="Release 0.3V">
    </a>
    <img src="https://img.shields.io/badge/WINDOWS-10%20%2F%2011-0d0d10?style=for-the-badge&logo=windows11&logoColor=white" alt="Windows">
    <img src="https://img.shields.io/badge/ARCH-AMD64-E5484D?style=for-the-badge" alt="Architecture">
    <a href="https://github.com/cr1mix/ReimaginedOS/releases">
      <img src="https://img.shields.io/github/downloads/cr1mix/ReimaginedOS/total?style=for-the-badge&logo=github&label=DOWNLOADS&color=E5484D" alt="Total Downloads">
    </a>
    <a href="https://discord.gg/NjkgT7vXBb">
      <img src="https://img.shields.io/badge/Discord-ReimaginedOS-0d0d10?style=for-the-badge&logo=discord&logoColor=white&labelColor=E5484D" alt="Discord">
    </a>
    <a href="https://reimaginedos.pages.dev">
      <img src="https://img.shields.io/badge/Site-reimaginedos.pages.dev-0d0d10?style=for-the-badge&logo=cloudflare&logoColor=E5484D" alt="Site">
    </a>
  </p>
</div>

---

<div align="center">

<table align="center" width="85%">
<tr>
<td width="65%" align="center">

<h2>Windows, reimagined.</h2>

ReimaginedOS is a Windows optimization playbook for <strong>AME Wizard</strong>.

<br>

Almost every tweak is optional. Choose what you want to change,
skip what you don't, and keep the parts of Windows you still use.
A small core (branding, diagnostics, boot safety) always applies.
A reboot is required after applying.

<br>

<strong>Performance · Debloat · Privacy · Gaming</strong>

</td>
<td width="35%" align="center">

<img src="https://github.com/user-attachments/assets/66d99414-6fb3-4e9e-9f81-a9ceda98a479" width="200" alt="ReimaginedOS Playbook">

</td>
</tr>
</table>

</div>

---

## What's new in 0.3v

- **Games**: start your games from the ToolBox. Background apps quiet down while you play, and afterwards you see your average FPS, 1% low, load, temperature and ping.
- **Live monitor, Cleanup and a new Home** in the ToolBox, plus many new switches.
- **Separate Intel and AMD tuning** that measures the clock before and after, and rolls back if turbo is lost.
- **Fortnite / Easy Anti-Cheat check** with the exact BIOS setting to change.
- **Baremetal preset** (not for beginners) and **five optional apps**, off by default.
- **Fixed on Windows 10**: the Start menu, installing apps without winget, and Defender scan settings.

> [!NOTE]
> **Balanced is still the best choice overall.**

Full list in the [0.3v release notes](https://github.com/cr1mix/ReimaginedOS/releases/tag/0.3v).

---

## Features

- **Fewer background processes**: services and scheduled tasks reduced.
- **Debloat, your choice**: Microsoft Store, Copilot, Widgets, OneDrive and Teams are only removed if you pick them.
- **Privacy**: optional telemetry, tracking and diagnostics settings.
- **Gaming**: optional power, timer, network and background-process settings.
- **Per-hardware tuning**: CPU, chassis and temperatures are measured at apply time. Laptops and desktops get different power plans.
- **NVIDIA**: low latency driver profile, separate for desktops and laptops.
- **ToolBox**: every tweak as a switch, with its real state and a way back. Also your games, a live monitor and a cleanup page.

---

## Meet the ToolBox

<p align="center">
  <img src="https://reimaginedos.pages.dev/assets/screens/toolbox-home.webp" width="700" alt="ReimaginedOS ToolBox">
</p>

Every tweak shows whether it is on, off or the Windows default, and can be switched back. Source in [`src/Source Code`](src/Source%20Code).

---

## Before you apply

- Uninstall or temporarily disable any other antivirus so it doesn't slow ReimaginedOS down while applying.
- Turn off Tamper Protection and Real-time protection in Windows Security.
- Turn off BitLocker or Device Encryption.
- Stay plugged in and connected to the internet.

---

## Getting started

1. Download `ReimaginedOS-0.3.0.apbx` from the [0.3v release](https://github.com/cr1mix/ReimaginedOS/releases/tag/0.3v) and [AME Wizard](https://download.ameliorated.io/AME%20Beta.zip). Password if asked: `malte`.
2. Open AME Wizard and drag the `.apbx` into it.
3. Choose your options and apply.
4. Reboot.

Coming from 0.2? Apply 0.3 over it; your original service backups are kept.

Something broke? Tell us on [Discord](https://discord.gg/NjkgT7vXBb).

---

## Defender

Your choice: keep Defender, change some of its settings, or disable it if you use another security solution.

> [!WARNING]
> Disabling security features reduces system security.

---

## Supported systems

x64 only.

- **Windows 10**: 19041 to 19045
- **Windows 11**: 22000, 22621, 22631, 26100, 26200, 26300

---

## Source

[`src/`](src) is the playbook source, the same files that are inside the `.apbx`.

---

## Links

<p align="center">
  <a href="https://reimaginedos.pages.dev/">
    <img src="https://img.shields.io/badge/Website-222222?style=flat-square&logo=google-chrome&logoColor=white" alt="Website">
  </a>
  <a href="https://discord.gg/NjkgT7vXBb">
    <img src="https://img.shields.io/badge/Discord-5865F2?style=flat-square&logo=discord&logoColor=white" alt="Discord">
  </a>
  <a href="https://tiktok.com/@cr1mix">
    <img src="https://img.shields.io/badge/TikTok-000000?style=flat-square&logo=tiktok&logoColor=white" alt="TikTok">
  </a>
  <a href="https://github.com/cr1mix">
    <img src="https://img.shields.io/badge/GitHub-cr1mix-181717?style=flat-square&logo=github&logoColor=white" alt="GitHub">
  </a>
</p>

---

<br>

<p align="center">
  <img src="https://avatars.githubusercontent.com/u/220206221?v=4" width="170" height="170" alt="𝕮𝖗1𝖒1𝖝">
</p>

<h2 align="center">𝕮𝖗1𝖒𝖎𝖝</h2>

<p align="center">
  <sub>Creator of ReimaginedOS :3</sub>
</p>

<br>

<p align="center">
  © 2026 𝕮𝖗1𝖒𝖎𝖝 · ReimaginedOS
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Windows%2C-REIMAGINED-E5484D?style=for-the-badge" alt="Windows, Reimagined">
  <br>
  <sub>Windows, <strong>Reimagined</strong>.</sub>
</p>
