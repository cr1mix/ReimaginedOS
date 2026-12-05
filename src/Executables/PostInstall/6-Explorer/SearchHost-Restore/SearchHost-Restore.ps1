param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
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
        Write-Output 'SearchEngine client package re-enable requested (needs reboot + Windows Update source if it fails)'
    } catch { Write-Output 'DISM re-enable skipped' }
    Write-Output 'done - reboot, then Start menu search works again'
    exit 0
}
try { Get-Process -Name SearchHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue } catch {}
$bk = 'C:\ReimaginedOS-ServiceBackup'
try { New-Item -ItemType Directory -Force -Path $bk | Out-Null } catch {}
$hits = @(Find-SearchHost)
foreach ($f in $hits) {
    try {
        Copy-Item -LiteralPath $f -Destination (Join-Path $bk 'SearchHost.exe.bak') -Force -ErrorAction SilentlyContinue
        & takeown.exe /F $f 2>$null | Out-Null
        & icacls.exe $f /grant 'administrators:F' /C 2>$null | Out-Null
        Rename-Item -LiteralPath $f -NewName 'SearchHost.exe.bak' -Force -ErrorAction Stop
        Write-Output ("SearchHost removed: " + $f)
    } catch {
        try {
            Add-Type -MemberDefinition ('[DllImport(' + [char]34 + 'kernel32.dll' + [char]34 + ', SetLastError = true, CharSet = CharSet.Unicode)] public static extern bool MoveFileEx(string a, string b, int f);') -Name SHBootRestore -Namespace ReimaginedOS -ErrorAction Stop
            [ReimaginedOS.SHBootRestore]::MoveFileEx($f, $null, 4) | Out-Null
            Write-Output ("SearchHost locked, boot-delete scheduled: " + $f)
        } catch { Write-Output ("SearchHost locked, manual retry needed: " + $f) }
    }
}
if ($hits.Count -eq 0) { Write-Output 'SearchHost.exe not found (already removed)' }
Write-Output 'done - reboot to complete'
exit 0