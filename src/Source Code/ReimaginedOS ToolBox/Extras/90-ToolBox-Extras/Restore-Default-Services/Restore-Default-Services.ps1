# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
# Puts the start type of every service back to what it was before the playbook changed any.
# Services that no longer exist are skipped: importing the .reg file as a whole would create empty entries for them.
$ErrorActionPreference = 'SilentlyContinue'
$bk = Join-Path $env:SystemDrive 'ReimaginedOS-ServiceBackup\windows-default-services.reg'
if (-not (Test-Path -LiteralPath $bk)) { Write-Output "No backup found at $bk"; exit 1 }
try { $lines = [IO.File]::ReadAllLines($bk) } catch { Write-Output ('The backup could not be read: ' + $_.Exception.Message); exit 1 }
$root = 'HKLM:\SYSTEM\CurrentControlSet\Services\'
$types = @{ 0 = 'boot'; 1 = 'system'; 2 = 'auto'; 3 = 'demand'; 4 = 'disabled' }
$name = ''; $found = 0; $changed = 0; $gone = 0; $failed = @()
foreach ($l in $lines) {
    if ($l -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]]+)\]') { $name = $Matches[1]; continue }
    if ($name -eq '' -or $l -notmatch '^"Start"=dword:([0-9a-fA-F]+)') { continue }
    $n = $name; $name = ''; $want = [Convert]::ToInt32($Matches[1], 16); $k = $root + $n
    if (-not (Test-Path -LiteralPath $k)) { $gone++; continue }
    $found++
    $p = Get-ItemProperty -LiteralPath $k
    if ($p.Start -eq $want) { continue }
    try { Set-ItemProperty -LiteralPath $k -Name Start -Value $want -Type DWord -Force -ErrorAction Stop }
    catch {
        # some services (DPS, TrkWks, WdiServiceHost, WdiSystemHost) can only be changed through the service manager
        $t = $types[$want]; if ($want -eq 2 -and $p.DelayedAutostart -eq 1) { $t = 'delayed-auto' }
        & sc.exe config $n start= $t 2>&1 | Out-Null
    }
    if ((Get-ItemProperty -LiteralPath $k).Start -eq $want) { $changed++ } else { $failed += $n }
}
if ($found -eq 0) { Write-Output 'The backup lists no service of this PC. Nothing was changed.'; exit 1 }
Write-Output "Services put back to their Windows default: $changed. Already right: $($found - $changed - $failed.Count). No longer installed: $gone."
if ($failed.Count) { Write-Output ('Could not be changed: ' + ($failed -join ', ')); exit 1 }
Write-Output 'Restart the PC to finish.'
exit 0
