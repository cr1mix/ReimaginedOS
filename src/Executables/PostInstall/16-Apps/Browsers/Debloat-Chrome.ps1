if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$k = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force -ErrorAction SilentlyContinue | Out-Null }
foreach ($p in @(
  @{N='PasswordManagerLeakCheckEnabled';V=0},
  @{N='PrivacySandboxAdEnrollmentEnabled';V=0},
  @{N='PrivacySandboxPromptEnabled';V=0},
  @{N='PrivacyGuideEnabled';V=0},
  @{N='DisablePrivacySandboxPromotions';V=1},
  @{N='ChromeRootStoreEnabled';V=1},
  @{N='SafeBrowsingEnabled';V=1},
  @{N='SafeBrowsingEnhancedProtectionEnabled';V=1},
  @{N='SearchSuggestEnabled';V=0},
  @{N='MetricsReportingEnabled';V=0},
  @{N='CloudReportingEnabled';V=0},
  @{N='PreloadEnabled';V=0}
)) { Set-ItemProperty -Path $k -Name $p.N -Value $p.V -Type DWord -Force -ErrorAction SilentlyContinue }
Write-Output 'Chrome policies applied'
exit 0