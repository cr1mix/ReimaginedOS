# ReimaginedOS

**Windows, reimagined.** An [AME Wizard](https://ameliorated.io/) playbook for a faster, quieter, more private
Windows 10/11 — with a native ToolBox that shows the live state of every tweak and a way back from every change.

Website: <https://reimaginedos.pages.dev/> · Discord: <https://discord.gg/NjkgT7vXBb> · License: GPLv3

## Layout

| Path | What |
| --- | --- |
| `playbook.conf` | Wizard pages, options, requirements, supported builds |
| `Configuration/main.yml` | Task order; `Configuration/Tasks/**` hold the actions (registry, services, appx, tuning…) |
| `Executables/Scripts` | Helper scripts the tasks run (auto-tune, power plan, NIC/MSI/device tuning, restore) |
| `Executables/PostInstall` | Every toggle as a script with `-Mode On|Off|Status`, plus Repair-Stability / Repair-Tuning |
| `Executables/ReimaginedOS ToolBox` | Published ToolBox build (installed to Program Files) |
| `Source Code` | ToolBox (WinUI 3), Timer and Sleep Check sources — see `Source Code/toolbox.txt` |

## Safety model

- Pre-checks: supported build, normal boot, BitLocker off. Restore point before applying.
- Backups before change: service start values, NIC class export + changed values, MSI snapshot, device power
  values, previous power plan, auto-tune power values, wizard choices (`C:\ReimaginedOS-ServiceBackup`,
  `%ProgramData%\ReimaginedOS`).
- Undo: ToolBox › Tuning & Recovery, or PostInstall › Repair-Tuning / Repair-Stability, ToolBox Extras ›
  Restore Default Services. Defender *deletion* is the only irreversible option.

## Development checks (none of these change the system)

- PowerShell syntax: parse every `.ps1` with `[System.Management.Automation.Language.Parser]::ParseFile`.
- YAML: load `Configuration/**/*.yml` with the AME tags registered (`!cmd:`, `!registryValue:` …).
- ToolBox: `dotnet build -c Release -p:Platform=x64`; run with `--simulate --no-elevate` to browse read-only. The build
  runs `Build/Import-Pack.ps1`, which compiles `Executables/PostInstall` and the ToolBox `Extras` into the exe.
- ToolBox states are read natively (`Services/NativeStatus.cs`). After changing a Status branch, update its reader and
  fingerprint, then run the ToolBox with `--verify-status --no-elevate` (and once elevated) and check
  `status-check.txt`: it lists every tweak whose native reading differs from its script.
- Status branches of PostInstall scripts are read-only and exit before any write. `PostInstall/Status-All.ps1`
  repeats every toggle's Status check in one pass; keep its row in step when a Status branch changes.

## Script rules

- Create registry keys only when missing: `if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force }`.
  `New-Item -Force` on a key that already exists deletes it with all its values and subkeys.
- When the install writes a machine policy, a toggle's On/Off changes that policy too; a per-user value
  cannot override it.
- Off restores the Windows default (remove the value, or the stock value where Windows ships one). Where the
  default differs per PC, On saves the old values to `%ProgramData%\ReimaginedOS\*.json` first and Off restores them.

## Packaging

```powershell
# publish the ToolBox first (Source Code/toolbox.txt), delete its bin/ and obj/, then:
.\package-apbx.ps1            # -> ..\ReimaginedOS-<version>.apbx  (7z, AES-256, password "malte")
```

See `CHANGELOG.md` for what changed in this version.
