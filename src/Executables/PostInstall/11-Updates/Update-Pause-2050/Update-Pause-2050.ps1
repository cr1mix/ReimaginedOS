if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$now = [DateTime]::UtcNow
$exp = [DateTime]::SpecifyKind([DateTime]'2050-01-01', [DateTimeKind]::Utc)
$fmt = 'yyyy-MM-ddTHH:mm:ssZ'
$inv = [Globalization.CultureInfo]::InvariantCulture
$s = 'HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings'
if (-not (Test-Path -LiteralPath $s)) { New-Item -Path $s -Force -ErrorAction SilentlyContinue | Out-Null }
Set-ItemProperty -Path $s -Name 'FlightSettingsMaxPauseDays' -Value ([int][Math]::Ceiling(($exp - $now).TotalDays) + 1) -Type DWord -Force
foreach ($n in 'PauseUpdatesStartTime', 'PauseFeatureUpdatesStartTime', 'PauseQualityUpdatesStartTime') { Set-ItemProperty -Path $s -Name $n -Value $now.ToString($fmt, $inv) -Type String -Force }
foreach ($n in 'PauseUpdatesExpiryTime', 'PauseFeatureUpdatesEndTime', 'PauseQualityUpdatesEndTime') { Set-ItemProperty -Path $s -Name $n -Value $exp.ToString($fmt, $inv) -Type String -Force }
Write-Output ('Windows Update paused until ' + $exp.ToString('yyyy-MM-dd') + ' (Update-Enable or Resume in Settings undoes it)')
