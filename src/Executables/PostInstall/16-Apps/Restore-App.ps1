param([Parameter(Mandatory)][ValidateSet('Edge', 'OneDrive', 'Paint', 'Xbox', 'Camera', 'Media-Player', 'Phone-Link',
        'Calculator', 'Notepad', 'Terminal', 'Photos', 'Snipping-Tool')][string]$App)
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Add-Winget.ps1"
function Install-Winget([string]$id, [string]$source = 'winget') {
    $wg = Get-Winget
    if (-not $wg) { throw 'winget (App Installer) not found - ToolBox > Apps > Microsoft Store > Repair, then try again' }
    if ($source -eq 'msstore') {
        Set-ServiceStart @('InstallService', 'ClipSVC', 'wlidsvc', 'DoSvc') 3
        Start-Service InstallService -ErrorAction SilentlyContinue
    }
    Write-Output "winget install $id ($source)"
    $a = @('install', '--id', $id, '--exact', '--source', $source, '--silent', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
    if ($source -eq 'winget') { $a += @('--scope', 'machine') }
    $bgKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'
    $bgOld = if ($source -eq 'msstore') { (Get-ItemProperty $bgKey -ErrorAction SilentlyContinue).LetAppsRunInBackground } else { $null }
    if ($null -ne $bgOld) { Remove-ItemProperty $bgKey -Name LetAppsRunInBackground; gpupdate.exe /target:computer /force | Out-Null }
    try { & $wg @a; $code = $LASTEXITCODE }
    finally { if ($null -ne $bgOld) { Set-ItemProperty $bgKey -Name LetAppsRunInBackground -Value $bgOld -Type DWord } }
    if ($code -ne 0 -and $code -ne -1978335189) {
        if ($source -eq 'msstore') { throw "winget exit code $code - if Store apps fail, install the Microsoft Store first (ToolBox > Apps > Microsoft Store > Install)" }
        throw "winget exit code $code"
    }
}
function Remove-Value([string]$key, [string[]]$names) {
    foreach ($n in $names) { Remove-ItemProperty -LiteralPath "Registry::$key" -Name $n -ErrorAction SilentlyContinue }
}
function Set-ServiceStart([string[]]$names, [int]$start) {
    foreach ($s in $names) {
        $k = "Registry::HKLM\SYSTEM\CurrentControlSet\Services\$s"
        if (-not (Test-Path $k)) { continue }
        if ((Get-ItemProperty $k).Start -eq $start) { continue }
        sc.exe config $s start= demand | Out-Null
        if ($LASTEXITCODE -ne 0) { Set-ItemProperty $k -Name Start -Value $start -Type DWord }
        Write-Output "service $s -> manual"
    }
}
function Clear-Removed([string]$family) {
    $st = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore'
    Remove-Item -LiteralPath "$st\Deprovisioned\$family" -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem "$st\EndOfLife" -ErrorAction SilentlyContinue | ForEach-Object { Remove-Item -LiteralPath (Join-Path $_.PSPath $family) -Recurse -Force -ErrorAction SilentlyContinue }
}
$family = @{ Xbox = 'Microsoft.GamingApp'; Paint = 'Microsoft.Paint'; Camera = 'Microsoft.WindowsCamera'; 'Media-Player' = 'Microsoft.ZuneMusic'; 'Phone-Link' = 'Microsoft.YourPhone'
    Calculator = 'Microsoft.WindowsCalculator'; Notepad = 'Microsoft.WindowsNotepad'; Terminal = 'Microsoft.WindowsTerminal'; Photos = 'Microsoft.Windows.Photos'; 'Snipping-Tool' = 'Microsoft.ScreenSketch' }[$App]
try {
    if ($family) { Clear-Removed ($family + '_8wekyb3d8bbwe') }
    switch ($App) {
        'Edge' {
            $p = 'HKLM\SOFTWARE\Policies\Microsoft\EdgeUpdate'
            Remove-Value $p @('InstallDefault', 'UpdateDefault', 'Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}', 'Update{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}',
                'Install{65C35B14-6C1D-4122-AC46-7148CC9D6497}', 'Update{65C35B14-6C1D-4122-AC46-7148CC9D6497}', 'CreateDesktopShortcutDefault')
            foreach ($k in 'HKLM\SOFTWARE\Microsoft\EdgeUpdate', 'HKLM\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate') { Remove-Value $k @('DoNotUpdateToEdgeWithChromium', 'IsEdgeStableUninstalled') }
            Install-Winget 'Microsoft.Edge'
        }
        'OneDrive' {
            Remove-Value 'HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive' @('DisableFileSyncNGSC', 'DisableFileSync')
            Remove-Value 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' @('DisableOneDriveFileSync')
            Install-Winget 'Microsoft.OneDrive'
        }
        'Xbox' {
            Set-ServiceStart @('XblAuthManager', 'XblGameSave', 'XboxNetApiSvc', 'XboxGipSvc') 3
            Install-Winget '9WZDNCRD1HKW' 'msstore'
            Install-Winget '9MWPM2CQNLHN' 'msstore'
            Install-Winget '9MV0B5HZVK9Z' 'msstore'
        }
        'Paint' { Install-Winget '9PCFS5B6T72H' 'msstore' }
        'Camera' { Install-Winget '9WZDNCRFJBBG' 'msstore' }
        'Media-Player' { Install-Winget '9WZDNCRFJ3PT' 'msstore' }
        'Phone-Link' { Install-Winget '9NMPJ99VJBWV' 'msstore' }
        'Calculator' { Install-Winget '9WZDNCRFHVN5' 'msstore' }
        'Notepad' { Install-Winget '9MSMLRH6LZF3' 'msstore' }
        'Terminal' { Install-Winget '9N0DX20HK701' 'msstore' }
        'Photos' { Install-Winget '9WZDNCRFJBH4' 'msstore' }
        'Snipping-Tool' { Install-Winget '9MZ95KL8MR0L' 'msstore' }
    }
    Write-Output "$App restored"
} catch { Write-Output "$App restore FAILED: $($_.Exception.Message)"; exit 1 }
exit 0
