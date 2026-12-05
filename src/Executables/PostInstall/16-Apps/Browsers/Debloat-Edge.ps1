if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
foreach ($p in @(
  @{N='StartupBoostEnabled';V=0}, @{N='HubsSidebarEnabled';V=0},
  @{N='EdgeShoppingAssistantEnabled';V=0}, @{N='ShowMicrosoftRewards';V=0},
  @{N='PersonalizationReportingEnabled';V=0}, @{N='SyncDisabled';V=1},
  @{N='DefaultBrowserSettingEnabled';V=0}, @{N='SearchSuggestEnabled';V=0},
  @{N='EdgeDiscoverEnabled';V=0}, @{N='WebWidgetAllowed';V=0},
  @{N='HideFirstRunExperience';V=1}
)) { Set-ItemProperty -Path $k -Name $p.N -Value $p.V -Type DWord -Force }
$np = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'
if (-not (Test-Path -LiteralPath $np)) { New-Item -Path $np -Force -ErrorAction SilentlyContinue | Out-Null }
Set-ItemProperty -Path $np -Name 'CreateDesktopShortcutDefault' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
Write-Output 'Edge policies applied (sidebar, shopping, rewards, discover, web widget off)'
exit 0