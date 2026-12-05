if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$firefoxDirs = @(
  (Join-Path $env:ProgramFiles 'Mozilla Firefox'),
  (Join-Path $env:ProgramFiles (Join-Path 'Mozilla Firefox' 'distribution')),
  (Join-Path $env:ProgramData 'Mozilla')
)
foreach ($d in $firefoxDirs) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force -ErrorAction SilentlyContinue | Out-Null } }
$dist = Join-Path $env:ProgramFiles 'Mozilla Firefox\distribution'
$policy = Join-Path $dist 'policies.json'
$json = '{"policies":{"DisableTelemetry":true,"DisableFirefoxStudies":true,"DisableSystemLogin":true,"DisableThirdPartySubmission":true,"DisableAppUpdate":false,"DisablePocket":true,"DontCheckDefaultBrowser":true,"NoDefaultBookmarks":true,"DisableFeedbackCommands":true,"FirefoxHome":{"SearchBar":"Google"},"Homepage":{"StartPage":"none"}}}'
Set-Content -Path $policy -Value $json -Encoding UTF8 -Force
Write-Output 'Firefox policies applied (telemetry, studies, system login off)'
exit 0