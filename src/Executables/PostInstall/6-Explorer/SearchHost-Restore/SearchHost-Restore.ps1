param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
$ErrorActionPreference = 'SilentlyContinue'
function Find-SearchHost {
    Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'SystemApps') -Directory -Filter 'MicrosoftWindows.Client.CBS_*' -Force -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'SearchHost.exe' } | Where-Object { Test-Path -LiteralPath $_ }
}
if ($Mode -eq 'Status') {
    try { $h = @(Find-SearchHost).Count } catch { $h = 0 }
    'DET|searchhost|' + $(if ($h -gt 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    $bk = 'C:\ReimaginedOS-ServiceBackup\SearchHost.exe.bak'
    try { Get-Process -Name SearchHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } catch {}
    $hits = @(Find-SearchHost)
    $inplace = @(Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'SystemApps') -Directory -Filter 'MicrosoftWindows.Client.CBS_*' -Force -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'SearchHost.exe.bak' } | Where-Object { Test-Path -LiteralPath $_ })
    if ($hits.Count -eq 0 -and (Test-Path -LiteralPath $bk)) {
        try {
            $destDir = Get-ChildItem -LiteralPath (Join-Path $env:SystemRoot 'SystemApps') -Directory -Filter 'MicrosoftWindows.Client.CBS_*' -Force -ErrorAction Stop | Select-Object -First 1
            $dest = Join-Path $destDir.FullName 'SearchHost.exe'
            & takeown.exe /F $destDir.FullName /R /D Y 2>$null | Out-Null
            & icacls.exe $destDir.FullName /grant 'administrators:F' /T /C 2>$null | Out-Null
            Copy-Item -LiteralPath $bk -Destination $dest -Force -ErrorAction Stop
            Write-Output 'SearchHost.exe restored from service backup'
        } catch { Write-Output ("restore from backup failed: " + $_.Exception.Message) }
    }
    foreach ($b in $inplace) {
        try {
            $dest = Join-Path (Split-Path $b) 'SearchHost.exe'
            if (-not (Test-Path -LiteralPath $dest)) {
                & takeown.exe /F $b 2>$null | Out-Null
                & icacls.exe $b /grant 'administrators:F' /C 2>$null | Out-Null
                Rename-Item -LiteralPath $b -NewName 'SearchHost.exe' -Force -ErrorAction Stop
                Write-Output ("SearchHost.exe restored in place: " + $dest)
            }
        } catch { Write-Output ("in-place restore failed: " + $_.Exception.Message) }
    }
    try {
        $d = & DISM.exe /Online /Enable-Feature /FeatureName:SearchEngine-Client-Package /NoRestart 2>&1 | Out-String
        Write-Output 'SearchEngine client package re-enable requested (restart the PC)'
    } catch { Write-Output 'DISM re-enable skipped' }
    if (@(Find-SearchHost).Count -eq 0) { Write-Output 'SearchHost.exe could not be restored: no backup found'; exit 1 }
    Write-Output 'Start menu search host restored (Windows default)'
    exit 0
} else {
    # 0.2.0 could not rename the file and scheduled its deletion at the next start, which On did not cancel. Take the
    # folder, stop SearchHost (it comes back) and rename in a short loop; the .bak stays next to it for the On side.
    $bk = 'C:\ReimaginedOS-ServiceBackup'
    try { New-Item -ItemType Directory -Force -Path $bk | Out-Null } catch {}
    $left = 0
    foreach ($f in @(Find-SearchHost)) {
        Copy-Item -LiteralPath $f -Destination (Join-Path $bk 'SearchHost.exe.bak') -Force -ErrorAction SilentlyContinue
        $dir = Split-Path $f
        & takeown.exe /F $dir /A 2>$null | Out-Null
        & icacls.exe $dir /grant '*S-1-5-32-544:F' /C 2>$null | Out-Null
        & takeown.exe /F $f /A 2>$null | Out-Null
        & icacls.exe $f /grant '*S-1-5-32-544:F' /C 2>$null | Out-Null
        Remove-Item -LiteralPath (Join-Path $dir 'SearchHost.exe.bak') -Force -ErrorAction SilentlyContinue
        $done = $false
        for ($i = 0; $i -lt 20 -and -not $done; $i++) {
            Get-Process -Name SearchHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 150
            try { Rename-Item -LiteralPath $f -NewName 'SearchHost.exe.bak' -Force -ErrorAction Stop; $done = $true } catch {}
        }
        if (-not $done) { $left++ }
    }
    if ($left -gt 0) { Write-Output 'SearchHost.exe is in use and could not be removed: sign out and try again'; exit 1 }
    Write-Output 'Start menu search host removed'
    exit 0
}
