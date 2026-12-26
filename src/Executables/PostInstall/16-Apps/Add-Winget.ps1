# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Loaded by Install-App.ps1 and Restore-App.ps1. A clean Windows 10 has no winget: this gets App Installer and the packages
# it needs from Microsoft's own winget-cli releases. Windows checks the signature of every package before it installs it.
function Get-Winget {
    $wg = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($wg) { return $wg.Source }
    $own = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $own) { return $own }
    if ([Environment]::OSVersion.Version.Build -ge 22000) { return $null }
    $ProgressPreference = 'SilentlyContinue'
    $dir = Join-Path $env:TEMP 'ReimaginedOS-Winget'
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $base = 'https://github.com/microsoft/winget-cli/releases/latest/download'
        Write-Host 'winget is missing: downloading App Installer from Microsoft (about 300 MB)'
        Invoke-WebRequest "$base/DesktopAppInstaller_Dependencies.zip" -OutFile "$dir\needs.zip" -UseBasicParsing -TimeoutSec 900 -ErrorAction Stop
        Expand-Archive "$dir\needs.zip" "$dir\needs" -Force
        foreach ($f in Get-ChildItem "$dir\needs\x64" -Filter *.appx) {
            try { Add-AppxPackage $f.FullName -ErrorAction Stop } catch { Write-Host "skipped $($f.Name) (a newer one is probably installed)" }
        }
        Invoke-WebRequest "$base/Microsoft.DesktopAppInstaller_8wekyb3d8bbwe.msixbundle" -OutFile "$dir\AppInstaller.msixbundle" -UseBasicParsing -TimeoutSec 900 -ErrorAction Stop
        Add-AppxPackage "$dir\AppInstaller.msixbundle" -ForceApplicationShutdown -ErrorAction Stop
        # without its package list a new winget on Windows 10 stops with 0x8a15000f
        if (-not (Get-AppxPackage Microsoft.Winget.Source*)) {
            Invoke-WebRequest 'https://cdn.winget.microsoft.com/cache/source2.msix' -OutFile "$dir\source2.msix" -UseBasicParsing -TimeoutSec 600 -ErrorAction Stop
            Add-AppxPackage "$dir\source2.msix" -ErrorAction Stop
        }
        for ($i = 0; $i -lt 30 -and -not (Test-Path $own); $i++) { Start-Sleep 1 }
        if (Test-Path $own) { Write-Host 'winget installed'; return $own }
        Write-Host 'winget did not show up after the install'
    } catch { Write-Host "winget could not be installed: $($_.Exception.Message)" }
    finally { Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue }
    return $null
}
