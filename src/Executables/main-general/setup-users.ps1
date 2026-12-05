$ErrorActionPreference = 'SilentlyContinue'
try { reg unload 'HKU\RTRDefault' 2>$null | Out-Null } catch {}

$stage = Join-Path $env:ProgramData 'ReimaginedOS'
$wpDest = "$env:SystemRoot\Web\Wallpaper\ReimaginedOS.png"

if (-not (Test-Path $wpDest)) {
    $staged = Join-Path $stage 'wallpaper.png'
    if (Test-Path $staged) {
        New-Item -ItemType Directory -Path (Split-Path $wpDest) -Force | Out-Null
        Copy-Item -Path $staged -Destination $wpDest -Force
    }
}

function Ensure-Wallpaper([string]$root) {
    if (-not (Test-Path $root)) { return }
    $p = "Registry::$root\Control Panel\Desktop"
    if (Test-Path $p) {
        Set-ItemProperty -Path $p -Name 'Wallpaper' -Value $wpDest -Type String -Force
        Set-ItemProperty -Path $p -Name 'WallPaperStyle' -Value '2' -Type String -Force
        Set-ItemProperty -Path $p -Name 'TileWallpaper' -Value '0' -Type String -Force
    }
}

function Ensure-Desktop([string]$prof) {
    if (-not (Test-Path $prof)) { return }
    $scDir = $prof
    try {
        $rk = Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction Stop | Where-Object { (Get-ItemProperty -Path $_.PSPath -ErrorAction SilentlyContinue).ProfileImagePath -eq $prof } | Select-Object -First 1
        if ($rk) {
            $dv = (Get-ItemProperty -Path ($rk.PSPath + '\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') -ErrorAction SilentlyContinue).Desktop
            if ($dv) {
                $ex = [Environment]::ExpandEnvironmentVariables($dv)
                if ($ex -and (Test-Path $ex)) { $scDir = $ex }
            }
        }
    } catch {}
    if ($scDir -eq $prof) { $scDir = Join-Path $prof 'Desktop' }
    New-Item -ItemType Directory -Path $scDir -Force | Out-Null
    try {
        $bomApps = Get-ChildItem -Path $scDir -Force | Where-Object { $_.Name -eq ([char]0xFEFF + 'apps') }
        foreach ($ba in $bomApps) {
            Get-ChildItem -LiteralPath $ba.FullName -Force | ForEach-Object {
                $dest = Join-Path $scDir $_.Name
                $i = 1
                while (Test-Path -LiteralPath $dest) { $dest = Join-Path $scDir ("{0} - {1}{2}" -f $_.BaseName, $i, $_.Extension); $i++ }
                Move-Item -LiteralPath $_.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
            }
            Remove-Item -LiteralPath $ba.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
    } catch {}
    Get-ChildItem -LiteralPath $scDir -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'OneDrive*.lnk' -or $_.Name -like 'OneDrive*.url' -or $_.Name -in @('Microsoft Edge.lnk', 'Edge.lnk', 'OneDrive.lnk', 'OneDrive - Personal.lnk', 'OneDrive - Business.lnk') } | ForEach-Object {
        try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop } catch {}
    }
}

function Retire-AppsFolder {
    $done = Join-Path $env:ProgramData 'ReimaginedOS\apps-retired.done'
    if (Test-Path -LiteralPath $done) { return }
    try {
        $ddirs = @()
        try { $pub = [Environment]::GetFolderPath('CommonDesktopDirectory'); if ($pub) { $ddirs += $pub } } catch {}
        try {
            foreach ($pl in (Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction Stop)) {
                try {
                    $prof = (Get-ItemProperty -Path $pl.PSPath -ErrorAction Stop).ProfileImagePath
                    if (-not $prof -or -not (Test-Path $prof)) { continue }
                    if ($pl.PSChildName -match '^S-1-5-(18|19|20)$') { continue }
                    if ($prof -match 'system32\\config\\systemprofile|ServiceProfiles') { continue }
                    $dd = Join-Path $prof 'Desktop'
                    try {
                        $dv = (Get-ItemProperty -Path ($pl.PSPath + '\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders') -ErrorAction SilentlyContinue).Desktop
                        if ($dv) { $ex = [Environment]::ExpandEnvironmentVariables($dv); if ($ex -and (Test-Path $ex)) { $dd = $ex } }
                    } catch {}
                    $ddirs += $dd
                } catch {}
            }
        } catch {}
        $remaining = 0
        foreach ($dd in ($ddirs | Select-Object -Unique)) {
            try {
                $ad = Join-Path $dd 'apps'
                if (-not (Test-Path -LiteralPath $ad)) { continue }
                Get-ChildItem -LiteralPath $ad -Force -ErrorAction SilentlyContinue | ForEach-Object {
                    $dest = Join-Path $dd $_.Name
                    $i = 1
                    while (Test-Path -LiteralPath $dest) { $dest = Join-Path $dd ("{0} - {1}{2}" -f $_.BaseName, $i, $_.Extension); $i++ }
                    Move-Item -LiteralPath $_.FullName -Destination $dest -Force -ErrorAction SilentlyContinue
                }
                if (-not (Get-ChildItem -LiteralPath $ad -Force -ErrorAction SilentlyContinue)) {
                    Remove-Item -LiteralPath $ad -Recurse -Force -ErrorAction SilentlyContinue
                } else { $remaining++}
            } catch {}
        }
        if ($remaining -eq 0) {
            New-Item -ItemType Directory -Path (Split-Path $done) -Force | Out-Null
            Set-Content -LiteralPath $done -Value ([string](Get-Date -Format o)) -Encoding ascii -Force | Out-Null
        }
    } catch {}
}

function Ensure-Avatar([string]$rootKey, [string]$prof, [string]$sid) {
}

function Ensure-TaskbarAndBg([string]$rootKey, [string]$prof) {
    if ($rootKey) {
        try {
            $wantAccent = $true
            try {
                if (Test-Path -LiteralPath 'C:\ReimaginedOS-ServiceBackup\options.txt') {
                    $wantAccent = (Get-Content -LiteralPath 'C:\ReimaginedOS-ServiceBackup\options.txt' -ErrorAction Stop) -contains 'dark-mode'
                }
            } catch {}
            if ($wantAccent) {
            $persKey = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
            New-Item -Path $persKey -Force -ErrorAction SilentlyContinue | Out-Null
            Set-ItemProperty -Path $persKey -Name 'AppsUseLightTheme' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $persKey -Name 'SystemUsesLightTheme' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $persKey -Name 'ColorPrevalence' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            Set-ItemProperty -Path $persKey -Name 'AutoColorization' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            try {
                $dwmKey = "Registry::$rootKey\Software\Microsoft\Windows\DWM"
                New-Item -Path $dwmKey -Force -ErrorAction SilentlyContinue | Out-Null
                Set-ItemProperty -Path $dwmKey -Name 'ColorPrevalence' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            } catch {}
            }
        } catch {}
        $tbKey = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\Explorer\Taskband"
        if (Test-Path $tbKey) { Remove-ItemProperty -Path $tbKey -Name 'Favorites' -Force -ErrorAction SilentlyContinue }
        $auxKey = "$tbKey\AuxilliaryPins"
        try {
            New-Item -Path $auxKey -Force -ErrorAction SilentlyContinue | Out-Null
            foreach ($pin in @('MailPin','OutlookPin','OutlookWebPin','CopilotPin','CopilotPWAPin','StorePin','DevHomePin','EdgePin','WidgetsPin','ChatPin','TaskViewPin','PhotosPin','SettingsPin','XboxPin','GamingPin','BingPin','ClipchampPin','PhonePin','PhoneLinkPin','TodoPin','LinkedInPin','SpotifyPin','TeamsPin','MailNewPin','OutlookNewPin','GetStartedPin','NotepadPin','SnippingToolPin')) {
                Set-ItemProperty -Path $auxKey -Name $pin -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
            }
        } catch {}
        if ($prof -and (Test-Path $prof)) {
            $qlTB = Join-Path $prof 'AppData\Roaming\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
            if (Test-Path $qlTB) {
                Get-ChildItem -Path $qlTB -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Extension -eq '.lnk' -and $_.Name -ne 'File Explorer.lnk' } | Remove-Item -Force -ErrorAction SilentlyContinue
                $imp = Join-Path $qlTB 'ImplicitAppShortcuts'
                if (Test-Path $imp) { Get-ChildItem -Path $imp -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Force -Recurse -ErrorAction SilentlyContinue }
            }
        }
        $tray = "Registry::$rootKey\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\TrayNotify"
        if (Test-Path $tray) {
            Remove-ItemProperty -Path $tray -Name 'IconStreams' -Force -ErrorAction SilentlyContinue
            Remove-ItemProperty -Path $tray -Name 'PastIconsStream' -Force -ErrorAction SilentlyContinue
        }
        $bg = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications"
        New-Item -Path $bg -Force | Out-Null
        $noXbox = $false
        try { $noXbox = (Get-Content -LiteralPath 'C:\ReimaginedOS-ServiceBackup\options.txt' -ErrorAction SilentlyContinue) -contains 'remove-xbox' } catch {}
        if ($noXbox) { Set-ItemProperty -Path $bg -Name 'GlobalUserDisabled' -Value 1 -Type DWord -Force }
        Set-ItemProperty -Path $bg -Name 'Migrated' -Value 1 -Type DWord -Force
        $recyc = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\Explorer\HideDesktopIcons\NewStartPanel"
        New-Item -Path $recyc -Force | Out-Null
        Set-ItemProperty -Path $recyc -Name '{645FF040-5081-101B-9F08-00AA002F954E}' -Value 0 -Type DWord -Force
        Set-ItemProperty -Path $recyc -Name '{2cc5cae3-caa0-4448-b7e2-9286b73e2026}' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
    }
    if ($prof -and (Test-Path $prof)) {
        $lmDir = Join-Path $prof 'AppData\Local\Microsoft\Windows\Shell'
        New-Item -ItemType Directory -Path $lmDir -Force | Out-Null
        $lm = Join-Path $lmDir 'LayoutModification.xml'
        @'
<?xml version="1.0" encoding="utf-8"?>
<LayoutModificationTemplate xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification" xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout" xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout" Version="1">
  <LayoutOptions StartTileGroupCellWidth="6" />
  <CustomTaskbarLayoutCollection PinListPlacement="Replace">
    <defaultlayout:TaskbarLayout>
      <TaskbarPinList>
        <DesktopApp DesktopApplicationLinkPath="%APPDATA%\Microsoft\Windows\Start Menu\Programs\File Explorer.lnk" />
      </TaskbarPinList>
    </defaultlayout:TaskbarLayout>
  </CustomTaskbarLayoutCollection>
</LayoutModificationTemplate>
'@ | Set-Content -Path $lm -Encoding ascii
    }
}

function Clear-OneDriveNamespace([string]$rootKey) {
    if (-not $rootKey) { return }
    try {
        $ns = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\Explorer\Desktop\NameSpace\{018D5C66-4533-4307-9B53-224DE2ED1FE6}"
        if (Test-Path -LiteralPath $ns) { Remove-Item -LiteralPath $ns -Recurse -Force -ErrorAction SilentlyContinue}
        foreach ($cl in @('Software\Classes\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}','Software\Classes\WOW6432Node\CLSID\{018D5C66-4533-4307-9B53-224DE2ED1FE6}')) {
            $p = "Registry::$rootKey\$cl"
            if (Test-Path -LiteralPath $p) { Set-ItemProperty -Path $p -Name 'System.IsPinnedToNameSpaceTree' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue }
        }
    } catch {}
}

function Clear-StartPins([string]$rootKey, [string]$prof) {
    if ($prof -and (Test-Path $prof)) {
        try {
            Get-ChildItem -LiteralPath (Join-Path $prof 'AppData\Local\Packages') -Directory -Filter 'Microsoft.Windows.StartMenuExperienceHost*' -Force -ErrorAction SilentlyContinue | ForEach-Object {
                Get-ChildItem -LiteralPath (Join-Path $_.FullName 'LocalState') -File -Filter 'start*.bin' -Force -ErrorAction SilentlyContinue | ForEach-Object {
                    try { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue} catch {}
                }
            }
        } catch {}
    }
    if ($rootKey) {
        try {
            $cs = "Registry::$rootKey\SOFTWARE\Microsoft\Windows\CurrentVersion\CloudStore\Store\Cache\DefaultAccount"
            if (Test-Path -LiteralPath $cs) {
                Get-ChildItem -LiteralPath $cs -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like '*start.tilegrid*' } | ForEach-Object {
                    try { Remove-Item -LiteralPath $_.PSPath -Recurse -Force -ErrorAction SilentlyContinue} catch {}
                }
            }
            $st = "Registry::$rootKey\Software\Microsoft\Windows\CurrentVersion\Start"
            if (Test-Path -LiteralPath $st) { Remove-ItemProperty -Path $st -Name 'Config' -Force -ErrorAction SilentlyContinue }
        } catch {}
    }
}

try { Get-Process -Name StartMenuExperienceHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue} catch {}
Retire-AppsFolder
$profileList = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\*' -ErrorAction SilentlyContinue
foreach ($pl in $profileList) {
    try {
        $sid = $pl.PSChildName
        if ($sid -match '^S-1-5-18$|^S-1-5-19$|^S-1-5-20$') { continue }
        $prof = $pl.ProfileImagePath
        if (-not $prof -or -not (Test-Path $prof)) { continue }
        $rootKey = 'HKEY_USERS\' + $sid
        $loaded = $false
        if (-not (Test-Path "Registry::$rootKey")) {
            if (Test-Path "$prof\NTUSER.DAT") {
                try { reg load "HKU\$sid" "$prof\NTUSER.DAT" | Out-Null; if ($?) { $loaded = $true } } catch {}
            }
        }
        Ensure-Wallpaper $rootKey
        Ensure-Desktop $prof
        Ensure-Avatar $rootKey $prof $sid
        Ensure-TaskbarAndBg $rootKey $prof
        Clear-StartPins $rootKey $prof
        Clear-OneDriveNamespace $rootKey
        if ($loaded) { try { reg unload "HKU\$sid" | Out-Null } catch {} }
    } catch {}
}

$defHive = "$env:SystemDrive\Users\Default\NTUSER.DAT"
if (Test-Path $defHive) {
    try {
        reg load 'HKU\RTRDefault' $defHive | Out-Null
        if ($?) {
Ensure-Wallpaper 'HKEY_USERS\RTRDefault'
Ensure-TaskbarAndBg 'HKEY_USERS\RTRDefault' "$env:SystemDrive\Users\Default"
Clear-StartPins 'HKEY_USERS\RTRDefault' "$env:SystemDrive\Users\Default"
Clear-OneDriveNamespace 'HKEY_USERS\RTRDefault'
            reg unload 'HKU\RTRDefault' | Out-Null
        }
    } catch { try { reg unload 'HKU\RTRDefault' | Out-Null } catch {} }
Ensure-Desktop "$env:SystemDrive\Users\Default"
try { Get-Process -Name StartMenuExperienceHost -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue} catch {}
}

try {
    reg add 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}' /ve /d 'Recycle Bin' /f | Out-Null
} catch {}

try {
    if (Test-Path $wpDest) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class ROUserWallpaper {
    public const uint SPI_SETDESKWALLPAPER = 20;
    public const uint SPIF_UPDATEINIFILE = 0x01;
    public const uint SPIF_SENDWININICHANGE = 0x02;
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
}
'@ -ErrorAction SilentlyContinue
        [ROUserWallpaper]::SystemParametersInfo(20, 0, $wpDest, 0x03) | Out-Null
    }
} catch {}

