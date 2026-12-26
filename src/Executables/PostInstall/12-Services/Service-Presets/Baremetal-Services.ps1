param([ValidateSet('Apply', 'List', 'Check')][string]$Action = 'Apply')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Baremetal service preset: what it turns off on top of Extreme. NOT FOR BEGINNERS.
# This PC is already in use, so every group is checked first: a service that something on this PC needs stays on, and
# is put back when Extreme's list turned it off. What cannot be checked counts as "in use".
# Defender, Windows Update, Wi-Fi, Bluetooth, printing, Xbox, Maps and Search keep following their own wizard pages.
#   -List   only prints the service names (Service-Preset-Restore.ps1 uses it to undo this preset)
#   -Check  prints what would stay on and why, changes nothing
$ErrorActionPreference = 'SilentlyContinue'
$base = 'HKLM:\SYSTEM\CurrentControlSet\Services'
$bkDir = 'C:\ReimaginedOS-ServiceBackup'

$groups = [ordered]@{
    hello     = @('NgcSvc', 'NgcCtnrSvc')
    biometric = @('WbioSrvc')
    smartcard = @('SCardSvr', 'ScDeviceEnum', 'SCPolicySvc', 'CertPropSvc', 'scfilter')
    drives    = @('LanmanWorkstation', 'lmhosts')
    shares    = @('LanmanServer')
    vpn       = @('iphlpsvc')
    discovery = @('fdPHost', 'FDResPub', 'SSDPSRV', 'upnphost')
    radio     = @('RmSvc')
    sensors   = @('SensorService', 'SensrSvc', 'SensorDataService')
    modem     = @('PhoneSvc', 'TapiSrv', 'icssvc')
    always    = @('lfsvc', 'DPS', 'WdiServiceHost', 'WdiSystemHost', 'diagsvc', 'WerSvc', 'PcaSvc', 'DusmSvc', 'ShellHWDetection',
                  'TrkWks', 'CscService', 'Fax', 'SEMgrSvc', 'WpcMonSvc', 'RetailDemo', 'wisvc', 'NcdAutoSetup', 'SysMain')
}
if ($Action -eq 'List') { $groups.Values | ForEach-Object { $_ }; exit 0 }

function Test-Device([string]$class) {
    # $true / $false, $null when Windows does not answer
    try { return [bool]@(Get-CimInstance -ClassName Win32_PnPEntity -Filter "ClassGuid='$class'" -ErrorAction Stop | Where-Object { $_.Present -ne $false }).Count } catch { return $null }
}
function Get-Profiles {
    @(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction Stop | Where-Object { $_.PSChildName -match '^S-1-(5-21|12-1)-' } | ForEach-Object {
        [pscustomobject]@{ Sid = $_.PSChildName; Path = [string](Get-ItemProperty -LiteralPath $_.PSPath).ProfileImagePath }
    })
}
$profiles = $null; try { $profiles = Get-Profiles } catch {}
$cs = $null; try { $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop } catch {}
$work = $null
if ($cs) {
    $work = [bool]$cs.PartOfDomain
    if (-not $work) { $work = [bool]@(Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\CloudDomainJoin\JoinInfo').Count }
}

$why = @{}
function Set-Keep([string]$group, $state, [string]$reason) {
    if ($state -eq $true) { $why[$group] = $reason }
    elseif ($null -eq $state) { $why[$group] = 'could not be checked' }
}

# Windows Hello PIN: a wrong guess locks the user out, so one hint is enough and only a clean "none" turns it off
$pin = $null
try {
    $pin = $false
    foreach ($k in @(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Authentication\Credential Providers\{D6886603-9D2F-4EB2-B667-1971041FA96B}' -ErrorAction Stop)) {
        if ((Get-ItemProperty -LiteralPath $k.PSPath).LogonCredsAvailable -ne 0) { $pin = $true }
    }
    if (-not $pin) {
        $ngc = Join-Path $env:SystemRoot 'ServiceProfiles\LocalService\AppData\Local\Microsoft\Ngc'
        if ([IO.Directory]::Exists($ngc)) { $pin = [IO.Directory]::GetFileSystemEntries($ngc).Length -gt 0 }
        # "For improved security, only allow Windows Hello sign-in for Microsoft accounts": no password box without it
        if ((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\PasswordLess\Device').DevicePasswordLessBuildVersion -eq 2) { $pin = $true }
    }
} catch { $pin = $null }
if ($work) { $pin = $true }
Set-Keep 'hello' $pin 'a Windows Hello PIN is set up'

$bio = $null
try {
    $bio = $false
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WinBio\AccountInfo') {
        $bio = [bool]@(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WinBio\AccountInfo' -ErrorAction Stop).Count
    }
    if (-not $bio) { $bio = Test-Device '{53D29EF7-377C-4D14-864B-EB3A85769359}' }
} catch { $bio = $null }
Set-Keep 'biometric' $bio 'fingerprint or face sign-in is available'

$sc = Test-Device '{50DD5230-BA8A-11D1-BF5D-0000F805F530}'
if ($sc -eq $false) { $sc = Test-Device '{990A2BD7-E738-46C7-B26F-1CF8FB9F1391}' }
if ($work) { $sc = $true }
Set-Keep 'smartcard' $sc 'a smart card reader or security key is present'

# mapped drives and network places are per user; a user who is not signed in cannot be read, so that counts as in use
$drv = $null; $vpn = $null
if ($null -ne $profiles) {
    $drv = $false
    foreach ($p in $profiles) {
        $h = "Registry::HKEY_USERS\$($p.Sid)"
        if (-not (Test-Path -LiteralPath $h)) { $drv = $null; break }
        $mp = @(Get-ChildItem "$h\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2" | Where-Object { $_.PSChildName -like '##*' }).Count
        if (@(Get-ChildItem "$h\Network").Count -or $mp) { $drv = $true; break }
    }
    try {
        $vpn = $false
        $books = @(Join-Path $env:ProgramData 'Microsoft\Network\Connections\Pbk') + @($profiles | Where-Object { $_.Path } | ForEach-Object { Join-Path $_.Path 'AppData\Roaming\Microsoft\Network\Connections\Pbk' })
        foreach ($b in $books) {
            if ([IO.Directory]::Exists($b) -and @([IO.Directory]::GetFiles($b, '*.pbk', 'AllDirectories') | Where-Object { [IO.File]::ReadAllText($_) -match '(?m)^\[.+\]' }).Count) { $vpn = $true }
        }
        if (-not $vpn) { $vpn = [bool]@(Get-CimInstance Win32_NetworkAdapter -ErrorAction Stop | Where-Object { $_.Name -match 'TAP-|Wintun|WireGuard|OpenVPN|Tailscale|ZeroTier|Hamachi|Radmin|\bVPN\b|Fortinet|AnyConnect|PANGP' }).Count }
    } catch { $vpn = $null }
}
if ($work -or $vpn) { $drv = $true }
Set-Keep 'drives' $drv 'network drives, a VPN or a work account are in use'

$shares = $null
try { $shares = [bool]@(Get-CimInstance Win32_Share -ErrorAction Stop | Where-Object { $_.Type -eq 0 -and $_.Name -notmatch '\$$' }).Count } catch {}
Set-Keep 'shares' $shares 'this PC shares a folder'

# IP Helper also carries Teredo (Xbox party chat) and the port forwarding of WSL
$ip = $vpn
if ($ip -eq $false) {
    $xbl = (Get-ItemProperty "$base\XblAuthManager" -Name Start).Start
    $ip = ($null -ne $xbl -and $xbl -ne 4) -or (Test-Path "$base\WSLService") -or (Test-Path "$base\LxssManager") -or [bool]@(Get-ChildItem "$base\PortProxy").Count
}
Set-Keep 'vpn' $ip 'a VPN, Xbox networking, WSL or a port forward uses it'

$net = $null
try { $net = [bool]@(Get-CimInstance Win32_Printer -ErrorAction Stop | Where-Object { $_.Network -or $_.PortName -match '^(WSD|IP_|\\\\|http|\d+\.)' }).Count } catch {}
if ((Get-ItemProperty "$base\Spooler" -Name Start).Start -eq 4) { $net = $false }
if ($drv) { $net = $true }
Set-Keep 'discovery' $net 'a network printer or network drives are in use'

$radio = Test-Device '{E0CBF06C-CD8B-4647-BB8A-263B43F0F974}'   # Bluetooth
if ($radio -eq $false) { try { $radio = [bool]@(Get-CimInstance -Namespace root\StandardCimv2 -ClassName MSFT_NetAdapter -ErrorAction Stop | Where-Object { $_.NdisPhysicalMedium -in 1, 8, 9, 10 }).Count } catch { $radio = $null } }
Set-Keep 'radio' $radio 'this PC has Wi-Fi or Bluetooth'
Set-Keep 'sensors' (Test-Device '{5175D334-C371-4806-B3BA-71FD53C9258D}') 'this PC has light or rotation sensors'
$modem = Test-Device '{4D36E96D-E325-11CE-BFC1-08002BE10318}'
if ($modem -eq $false) { try { $modem = [bool]@(Get-CimInstance -Namespace root\StandardCimv2 -ClassName MSFT_NetAdapter -ErrorAction Stop | Where-Object { $_.NdisPhysicalMedium -eq 8 }).Count } catch { $modem = $null } }
Set-Keep 'modem' $modem 'this PC has a modem or a SIM card'

if ($Action -eq 'Check') {
    foreach ($g in $groups.Keys) { '{0,-10} {1,-40} {2}' -f $g, ($groups[$g] -join ','), $(if ($why.ContainsKey($g)) { "stays on: $($why[$g])" } else { 'off' }) }
    exit 0
}
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }

# start types to go back to: Windows' own from the first playbook run, else what this PC had before this preset ran
function Read-Starts([string]$file) {
    $map = @{}; $cur = ''
    foreach ($l in @(Get-Content -LiteralPath $file)) {
        if ($l -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]]+)\]') { $cur = $Matches[1] }
        elseif ($cur -and $l -match '"Start"=dword:([0-9a-fA-F]+)') { $map[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = '' }
    }
    return $map
}
$defs = Read-Starts (Join-Path $bkDir 'windows-default-services.reg')
$mineFile = Join-Path $bkDir 'baremetal-before.reg'
$all = @($groups.Values | ForEach-Object { $_ })
if (-not (Test-Path -LiteralPath $mineFile)) {
    $txt = @('Windows Registry Editor Version 5.00', '')
    foreach ($n in $all) {
        $s = (Get-ItemProperty -LiteralPath "$base\$n" -Name Start).Start
        if ($null -ne $s) { $txt += "[HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\$n]"; $txt += '"Start"=dword:{0:x8}' -f [int]$s; $txt += '' }
    }
    New-Item -ItemType Directory -Force -Path $bkDir | Out-Null
    Set-Content -LiteralPath $mineFile -Value $txt -Encoding ascii -Force
}
if (-not (Test-Path -LiteralPath $mineFile)) { Write-Output 'The backup could not be written - nothing was changed.'; exit 1 }
$before = Read-Starts $mineFile

$off = 0; $failed = @()
foreach ($g in $groups.Keys) {
    $keep = $why.ContainsKey($g)
    if ($keep) { Write-Output "stays on: $($groups[$g] -join ', ') ($($why[$g]))" }
    foreach ($n in $groups[$g]) {
        $k = "$base\$n"
        $now = (Get-ItemProperty -LiteralPath $k -Name Start).Start
        if ($null -eq $now) { continue }
        $want = 4
        if ($keep) {
            if ($now -ne 4) { continue }
            $want = if ($defs.ContainsKey($n)) { $defs[$n] } elseif ($before.ContainsKey($n)) { $before[$n] } else { 3 }
        }
        if ($now -eq $want) { continue }
        Set-ItemProperty -LiteralPath $k -Name Start -Value $want -Type DWord -Force
        # protected keys such as DPS can only be changed through the service manager
        if ((Get-ItemProperty -LiteralPath $k -Name Start).Start -ne $want) { & sc.exe config $n start= (@('boot', 'system', 'auto', 'demand', 'disabled')[$want]) 2>&1 | Out-Null }
        if ((Get-ItemProperty -LiteralPath $k -Name Start).Start -ne $want) { $failed += $n } elseif ($want -eq 4) { $off++ }
    }
}
if ($failed.Count) { Write-Output "Windows refused to change: $($failed -join ', ')" }
Write-Output "Baremetal: $off more services off. Takes effect after a restart."
exit 0
