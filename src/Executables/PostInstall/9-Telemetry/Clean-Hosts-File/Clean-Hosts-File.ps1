param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $c = Get-Content (Join-Path $env:SystemRoot 'System32\drivers\etc\hosts') -Raw -ErrorAction Stop } catch { $c = '' }; 'DET|hosts_filter|' + $(if($c.Contains('0.0.0.0')){'off'}else{'on'})
    exit 0
}
if ($Mode -eq 'On') {
                    $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
                    $bak = Join-Path $env:ProgramData 'ReimaginedOS\hosts-backup'
                    try { New-Item -ItemType Directory -Force -Path (Split-Path $bak -Parent) | Out-Null; Copy-Item -LiteralPath $hosts -Destination $bak -Force -ErrorAction SilentlyContinue } catch {}
                    $content = ''
                    try { $content = Get-Content -Path $hosts -Raw -ErrorAction SilentlyContinue } catch {}
                    if ($content) {
                      $lines = $content -split '\r?\n'
                      $kept = $lines | Where-Object { $_ -notmatch '^\s*0\.0\.0\.0\s' -and $_ -notmatch '(?i)telemetry\.microsoft|watson\.telemetry|events\.data\.microsoft' }
                      if ($kept.Count -ne $lines.Count) { Set-Content -Path $hosts -Value $kept -Encoding ASCII -Force }
                    }
                    ipconfig /flushdns | Out-Null
                    Write-Output 'Hosts file cleaned - no 0.0.0.0 entries (telemetry stays blocked via policy, no Defender false positives)'
} else {
                    $hosts = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
                    $bak = Join-Path $env:ProgramData 'ReimaginedOS\hosts-backup'
                    $alt = "$hosts.reimaginedos.bak"
                    if (Test-Path $bak) {
                      Copy-Item -Path $bak -Destination $hosts -Force
                      Write-Output 'Hosts file restored from backup'
                    } else {
                      Write-Output 'No hosts backup found - nothing to restore'
                    }
                    ipconfig /flushdns | Out-Null
}
exit 0