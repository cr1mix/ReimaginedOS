param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# On saves only a file that has blocks, so cleaning twice keeps the backup; Off only restores a backup that has them.
$ErrorActionPreference = 'SilentlyContinue'
$hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$bak = Join-Path $env:ProgramData 'ReimaginedOS\hosts-backup'
function Test-Blocks([string]$p) { $c = ''; try { $c = Get-Content -LiteralPath $p -Raw -ErrorAction Stop } catch {}; [bool]($c -and $c.Contains('0.0.0.0')) }
if ($Mode -eq 'Status') {
    'DET|hosts_filter|' + $(if (Test-Blocks $hosts) {'off'} else {'on'})
    exit 0
}
if ($Mode -eq 'On') {
    if (Test-Blocks $hosts) {
        New-Item -ItemType Directory -Force -Path (Split-Path $bak -Parent) | Out-Null
        Copy-Item -LiteralPath $hosts -Destination $bak -Force
        $lines = (Get-Content -LiteralPath $hosts -Raw) -split '\r?\n'
        $kept = $lines | Where-Object { $_ -notmatch '^\s*0\.0\.0\.0\s' -and $_ -notmatch '(?i)telemetry\.microsoft|watson\.telemetry|events\.data\.microsoft' }
        Set-Content -LiteralPath $hosts -Value $kept -Encoding ASCII -Force
        ipconfig /flushdns | Out-Null
    }
    if (Test-Blocks $hosts) { Write-Output 'The hosts file could not be cleaned.'; exit 1 }
    Write-Output 'Hosts file cleaned - no 0.0.0.0 entries (telemetry stays blocked via policy, no Defender false positives)'
} else {
    if (-not (Test-Blocks $bak)) { Write-Output 'No hosts backup with blocks found - nothing to restore'; exit 0 }
    Copy-Item -LiteralPath $bak -Destination $hosts -Force
    ipconfig /flushdns | Out-Null
    Write-Output 'Hosts file restored from backup'
}
exit 0
