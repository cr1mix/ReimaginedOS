param([switch]$LoginOnly)
$ErrorActionPreference = 'SilentlyContinue'
$scheme = 'Cursor'
$winCur = "$env:SystemRoot\Cursors\Cursor"
$c = Join-Path $winCur 'base'
$a = Join-Path $winCur 'purple'

if (-not (Test-Path (Join-Path $c 'pointer.cur'))) { Write-Output 'CURSORS_SOURCE_MISSING (skip)'; exit 0 }

$map = [ordered]@{
  'AppStarting'   = "$a\working.ani"
  'Arrow'         = "$c\pointer.cur"
  'crosshair'     = "$c\precision.cur"
  'precisionhair' = "$c\precision.cur"
  'Hand'          = "$c\link.cur"
  'Help'          = "$c\help.cur"
  'IBeam'         = "$c\beam.cur"
  'No'            = "$c\unavailable.cur"
  'NWPen'         = "$c\handwriting.cur"
  'SizeAll'       = "$c\move.cur"
  'SizeNESW'      = "$c\dgn2.cur"
  'SizeNS'        = "$c\vert.cur"
  'SizeNWSE'      = "$c\dgn1.cur"
  'SizeWE'        = "$c\horz.cur"
  'UpArrow'       = "$c\alternate.cur"
  'Wait'          = "$a\busy.ani"
  'Person'        = "$c\person.cur"
  'Pin'           = "$c\pin.cur"
}

$list = (@($map.Values) + @($c + '\pointer.cur', $c + '\help.cur', $a + '\working.ani', $a + '\busy.ani', $c + '\precision.cur', $c + '\beam.cur', $c + '\handwriting.cur', $c + '\unavailable.cur', $c + '\vert.cur', $c + '\horz.cur', $c + '\dgn1.cur', $c + '\dgn2.cur', $c + '\move.cur', $c + '\alternate.cur', $c + '\link.cur', $c + '\person.cur', $c + '\pin.cur')) -join ','

function Set-CursorScheme {
    param([string]$root)
    $key = Join-Path $root 'Control Panel\Cursors'
    New-Item -Path $key -Force | Out-Null
    Set-ItemProperty -Path $key -Name '(default)' -Value $scheme -Type ExpandString
    foreach ($k in $map.Keys) { Set-ItemProperty -Path $key -Name $k -Value $map[$k] -Type ExpandString }
    $schKey = Join-Path $key 'Schemes'
    New-Item -Path $schKey -Force | Out-Null
    New-ItemProperty -Path $schKey -Name $scheme -Value $list -PropertyType ExpandString -Force | Out-Null
}

$runCmd = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%SystemRoot%\Cursors\install-cursors.ps1" -LoginOnly'

function Add-LoginRun {
    param([string]$root)
    $run = Join-Path $root 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    New-Item -Path $run -Force | Out-Null
    Set-ItemProperty -Path $run -Name 'ReimaginedOSCursors' -Value $runCmd -Type ExpandString
}

function Remove-LoginRun {
    param([string]$root)
    $run = Join-Path $root 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
    Remove-ItemProperty -Path $run -Name 'ReimaginedOSCursors' -ErrorAction SilentlyContinue | Out-Null
}

if ($LoginOnly.IsPresent) {
    Set-CursorScheme 'Registry::HKEY_CURRENT_USER'
    Add-Type -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true)]
public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
'@ -Name CursorNative -Namespace ReimaginedOS
    [ReimaginedOS.CursorNative]::SystemParametersInfo(0x0057, 0, $scheme, 0x03) | Out-Null
    Remove-LoginRun 'Registry::HKEY_CURRENT_USER'
    Write-Output 'CURSORS_APPLIED_LOGIN'
    exit 0
}

foreach ($sid in [Microsoft.Win32.Registry]::Users.GetSubKeyNames()) {
    if ($sid -in @('.DEFAULT', 'S-1-5-18', 'S-1-5-19', 'S-1-5-20')) { continue }
    Set-CursorScheme "Registry::HKEY_USERS\$sid"
    Add-LoginRun "Registry::HKEY_USERS\$sid"
}

$skip = @('S-1-5-18', 'S-1-5-19', 'S-1-5-20')
Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue | ForEach-Object {
    if ($_.SID -in $skip) { return }
    $nt = Join-Path $_.LocalPath 'NTUSER.DAT'
    if (-not (Test-Path $nt)) { return }
    $mount = "RIOS_" + ($_.SID -replace '-', '_')
    $already = [Microsoft.Win32.Registry]::Users.GetSubKeyNames() -contains $mount
    if (-not $already) {
        reg load "HKU\$mount" $nt 2>$null | Out-Null
    }
    $hku = "Registry::HKEY_USERS\$mount"
    if (Test-Path $hku) {
        Set-CursorScheme $hku
        Add-LoginRun $hku
        if (-not $already) { reg unload "HKU\$mount" 2>$null | Out-Null }
    }
}

$defHive = "$env:SystemDrive\Users\Default\NTUSER.DAT"
if (Test-Path $defHive) {
    $mount = 'RIOS_Default'
    reg load "HKU\$mount" $defHive 2>$null | Out-Null
    if (Test-Path "Registry::HKEY_USERS\$mount") {
        Set-CursorScheme "Registry::HKEY_USERS\$mount"
        Add-LoginRun "Registry::HKEY_USERS\$mount"
        reg unload "HKU\$mount" 2>$null | Out-Null
    }
}

Add-Type -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true)]
public static extern bool SystemParametersInfo(uint uiAction, uint uiParam, string pvParam, uint fWinIni);
'@ -Name CursorNative -Namespace ReimaginedOS
$interactive = (Get-Process -Name 'explorer' -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -ne 0 } | Select-Object -First 1)
if ($interactive) {
    [ReimaginedOS.CursorNative]::SystemParametersInfo(0x0057, 0, $null, 0x03) | Out-Null
    Write-Output 'CURSORS_LIVE_APPLIED'
}

Write-Output "CURSORS_INSTALLED:$scheme"