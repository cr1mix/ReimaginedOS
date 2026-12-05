$ErrorActionPreference = 'SilentlyContinue'
$root = $PSScriptRoot
Push-Location -LiteralPath $root
trap { try { Pop-Location -ErrorAction SilentlyContinue } catch {} }



try {
    foreach ($ifeo in @(
        'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\winver.exe',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\winver.exe'
    )) {
        if (Test-Path $ifeo) {
            Remove-Item -Path $ifeo -Recurse -Force
        }
    }

    reg add 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' /v RegisteredOwner /t REG_SZ /d 'cr1mix' /f | Out-Null
    reg add 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' /v RegisteredOrganization /t REG_SZ /d 'ReimaginedOS' /f | Out-Null
    reg add 'HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion' /v ProductName /t REG_SZ /d 'ReimaginedOS' /f | Out-Null
} catch {}

try {
    try { Rename-Computer -NewName 'REIMAGINEDOS' -Force -ErrorAction Stop} catch {}
    foreach ($ck in @('HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName','HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ActiveComputerName')) {
        try { Set-ItemProperty -Path $ck -Name 'ComputerName' -Value 'REIMAGINEDOS' -Type String -Force} catch {}
    }
    try { bcdedit /set description 'ReimaginedOS Beta Test v0.2V' 2>&1 | Out-Null} catch {}
reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' /v Manufacturer /t REG_SZ /d 'ReimaginedOS 0.2V' /f | Out-Null
reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' /v Model /t REG_SZ /d 'made by cr1mix' /f | Out-Null
    reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' /v SupportHours /t REG_SZ /d '24/7' /f | Out-Null
    reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' /v SupportURL /t REG_SZ /d 'https://discord.com/invite/NjkgT7vXBb' /f | Out-Null
} catch {}

try {
    Add-Type -AssemblyName System.Drawing
    $logoDir = "$env:SystemRoot\Branding\ReimaginedOS"
    New-Item -ItemType Directory -Path $logoDir -Force | Out-Null
    $bmpPath = "$logoDir\logo.bmp"
    $bmp = New-Object System.Drawing.Bitmap(120, 120)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(16, 16, 24))
    $g.FillRectangle($bg, 0, 0, 120, 120)
    $accent = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(120, 90, 255))
    $g.FillEllipse($accent, 42, 14, 36, 36)
    $txt = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $font = New-Object System.Drawing.Font('Segoe UI', 8.5, [System.Drawing.FontStyle]::Bold)
    $fmt = New-Object System.Drawing.StringFormat
    $fmt.Alignment = [System.Drawing.StringAlignment]::Center
    $g.DrawString('Reimagined', $font, $txt, (New-Object System.Drawing.RectangleF(0, 58, 120, 18)), $fmt)
    $g.DrawString('OS', $font, $txt, (New-Object System.Drawing.RectangleF(0, 74, 120, 18)), $fmt)
    $g.DrawString('cr1mix', (New-Object System.Drawing.Font('Segoe UI', 7)), $txt, (New-Object System.Drawing.RectangleF(0, 96, 120, 14)), $fmt)
    $g.Dispose()
    $bmp.Save($bmpPath, [System.Drawing.Imaging.ImageFormat]::Bmp)
    $bmp.Dispose()
    reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation' /v Logo /t REG_SZ /d $bmpPath /f | Out-Null
} catch {}

try {
    $stable = "$env:ProgramData\ReimaginedOS"
    New-Item -ItemType Directory -Path $stable -Force | Out-Null
    foreach ($a in @('discord.ico', 'tiktok.ico', 'ReimaginedOS ToolBox.lnk')) {
        $src = Join-Path $root $a
        if (Test-Path $src) { Copy-Item -Path $src -Destination (Join-Path $stable $a) -Force}
    }
} catch {}

try {
    $wpSrc = Join-Path $root 'wallpaper.png'
    $wpDest = "$env:SystemRoot\Web\Wallpaper\ReimaginedOS.png"
    if (Test-Path $wpSrc) {
        New-Item -ItemType Directory -Path (Split-Path $wpDest) -Force | Out-Null
        Copy-Item -Path $wpSrc -Destination $wpDest -Force
    }

    $wallApply = {
        param([string]$hive, [string]$wpDest)
        $p = "Registry::$hive\Control Panel\Desktop"
        if (Test-Path $p) {
            Set-ItemProperty -Path $p -Name 'Wallpaper' -Value $wpDest -Force
            Set-ItemProperty -Path $p -Name 'WallPaperStyle' -Value '2' -Force
            Set-ItemProperty -Path $p -Name 'TileWallpaper' -Value '0' -Force
        }
    }

    foreach ($sid in [Microsoft.Win32.Registry]::Users.GetSubKeyNames()) {
        if ($sid -in @('.DEFAULT', 'S-1-5-18', 'S-1-5-19', 'S-1-5-20')) { continue }
        try { & $wallApply "HKEY_USERS\$sid" $wpDest} catch {}
    }

    $defHive = "$env:SystemDrive\Users\Default\NTUSER.DAT"
    if (Test-Path $defHive) {
        try {
            reg load 'HKU\ReimaginedOSDefault' $defHive | Out-Null
            if ($?) {
                & $wallApply 'HKEY_USERS\ReimaginedOSDefault' $wpDest
                reg unload 'HKU\ReimaginedOSDefault' | Out-Null
            }
        } catch { try { reg unload 'HKU\ReimaginedOSDefault' | Out-Null } catch {} }
    }

    try {
        if (-not ([System.Management.Automation.PSTypeName]'ReimaginedOS.DesktopWallpaper').Type) {
            Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class RODesktopWallpaper {
    public const int SetDesktopWallpaper = 20;
    public const int UpdateIniFile = 0x01;
    public const int SendWinIniChange = 0x02;
    [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
    private static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
    public static void SetWallpaper(string path) {
        SystemParametersInfo(SetDesktopWallpaper, 0, path, UpdateIniFile | SendWinIniChange);
    }
}
'@
        }
        [RODesktopWallpaper]::SetWallpaper($wpDest)
    } catch {}
} catch {}


try { Pop-Location -ErrorAction SilentlyContinue } catch {}
Write-Output 'BRANDING_DONE'



