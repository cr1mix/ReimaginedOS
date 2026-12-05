if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'
if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
foreach ($p in @(
  @{N='BraveRewardsDisabled';V=1}, @{N='BraveWalletDisabled';V=1},
  @{N='BraveVPNDisabled';V=1}, @{N='BraveAIChatEnabled';V=0},
  @{N='BraveNewsDisabled';V=1},
  @{N='TorDisabled';V=1}, @{N='BraveSyncUrl';V=''}
)) {
  if ($p.V -is [string]) { Set-ItemProperty -Path $k -Name $p.N -Value $p.V -Type String -Force }
  else { Set-ItemProperty -Path $k -Name $p.N -Value $p.V -Type DWord -Force }
}
Write-Output 'Brave policies applied'
exit 0