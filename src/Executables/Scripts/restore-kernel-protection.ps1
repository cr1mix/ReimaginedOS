# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
# Puts the boot chain and kernel protection back to the genuine Windows state that anticheats check (Easy Anti-Cheat,
# EA Javelin, Vanguard, FACEIT). It only removes overrides; it never fakes Secure Boot, TPM or a measurement.
#   -Auto         playbook: only when an older mitigations-off / delete-defender run left something behind
#   -Force        ToolBox and PostInstall: everything the playbook can have changed
#   -BitLockerOk  the user has the BitLocker recovery key (boot changes can make Windows ask for it)
#   -Undo         puts the values back that the last run changed
param([switch]$Auto, [switch]$Force, [switch]$BitLockerOk, [switch]$Undo)
$ErrorActionPreference = 'SilentlyContinue'
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
if (-not $Auto -and -not $Force -and -not $Undo) { $Auto = $true }

$root = 'C:\ReimaginedOS-ServiceBackup\kernel-protection'
$ccs  = 'HKLM:\SYSTEM\CurrentControlSet'
$dg   = "$ccs\Control\DeviceGuard"
$sm   = "$ccs\Control\Session Manager"
$kern = "$ccs\Control\Session Manager\kernel"
$lsa  = "$ccs\Control\Lsa"
$gfx  = "$ccs\Control\GraphicsDrivers"
$svc  = "$ccs\Services"

if ($Undo) {
    $last = Get-ChildItem -LiteralPath $root -Directory | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'changes.json') } | Sort-Object Name -Descending | Select-Object -First 1
    if (-not $last) { Write-Output 'No earlier run to undo.'; exit 1 }
    foreach ($c in @(Get-Content -LiteralPath (Join-Path $last.FullName 'changes.json') -Raw | ConvertFrom-Json | ForEach-Object { $_ })) {
        if ($c.type -eq 'bcd') { & bcdedit.exe /set $c.store $c.name $c.old 2>&1 | Out-Null }
        elseif ($c.type -eq 'reg') {
            if ($null -eq $c.old) { Remove-ItemProperty -LiteralPath $c.path -Name $c.name -Force }
            else {
                if (-not (Test-Path -LiteralPath $c.path)) { New-Item -Path $c.path -Force | Out-Null }
                $v = if ($c.kind -eq 'Binary') { [byte[]]@($c.old) } else { $c.old }
                New-ItemProperty -LiteralPath $c.path -Name $c.name -Value $v -PropertyType $c.kind -Force | Out-Null
            }
        }
    }
    Rename-Item -LiteralPath (Join-Path $last.FullName 'changes.json') -NewName 'changes-undone.json' -Force
    Write-Output "Undone: the values from before $($last.Name) are back - REBOOT to apply"
    exit 0
}

# --- what is on right now ---------------------------------------------------
function Get-Val([string]$path, [string]$name) { return (Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction SilentlyContinue).$name }
function Get-BcdValue([string]$store, [string]$name) {
    $l = & bcdedit.exe /enum $store 2>$null | Select-String -Pattern ('^' + $name + '\s+(.+)$') | Select-Object -First 1
    if ($l) { return $l.Matches[0].Groups[1].Value.Trim() } else { return $null }
}
$bitLocker = $false
try { $bitLocker = ((Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -ErrorAction Stop | Where-Object { $_.DriveLetter -eq $env:SystemDrive }).ProtectionStatus -eq 1) } catch {}

$optOut = Get-Val $dg 'HyperVVirtualizationBasedSecurityOptout'
$mo = Get-Val $kern 'MitigationOptions'
$allOff = [bool]($mo -and (@($mo | Where-Object { $_ -ne 0x22 }).Count -eq 0))
$hadMitOff = ($optOut -eq 1) -or $allOff

$wdSys = Join-Path $env:SystemRoot 'System32\drivers\wd\WdBoot.sys'
$wdKey = "$svc\WdBoot"
$wdOff = $false
if (Test-Path -LiteralPath $wdSys) { $wdOff = (-not (Test-Path -LiteralPath $wdKey)) -or ((Get-Val $wdKey 'Start') -eq 4) }

$bcdNames = @('integrityservices')
if ($Force) { $bcdNames = @('integrityservices', 'nointegritychecks', 'testsigning', 'debug', 'bootdebug', 'disableelamdrivers') }
$bcdTodo = @()
foreach ($store in '{current}', '{bootmgr}', '{globalsettings}') {
    foreach ($n in $bcdNames) { $v = Get-BcdValue $store $n; if ($v) { $bcdTodo += [pscustomobject]@{ store = $store; name = $n; old = $v; new = $null } } }
}
if ((Get-BcdValue '{current}' 'nx') -eq 'AlwaysOff') { $bcdTodo += [pscustomobject]@{ store = '{current}'; name = 'nx'; old = 'AlwaysOff'; new = 'OptIn' } }
if (($Force -or $hadMitOff) -and (Get-BcdValue '{current}' 'hypervisorlaunchtype') -eq 'Off') { $bcdTodo += [pscustomobject]@{ store = '{current}'; name = 'hypervisorlaunchtype'; old = 'Off'; new = 'Auto' } }

if ($Auto -and -not $hadMitOff -and -not $wdOff -and $bcdTodo.Count -eq 0) { Write-Output 'kernel protection: no leftovers from an older run - nothing to restore'; exit 0 }
if ($bitLocker -and -not $BitLockerOk) {
    if ($Force) { Write-Output 'BitLocker is on. After a boot change Windows can ask for the recovery key. Save it first (account.microsoft.com/devices/recoverykey), then run this again with -BitLockerOk. Nothing was changed.'; exit 3 }
    $bcdTodo = @(); Write-Output 'BitLocker is on: boot values left alone'
}

# --- backup -----------------------------------------------------------------
$dir = Join-Path $root (Get-Date -Format 'yyyyMMdd-HHmmss')
New-Item -ItemType Directory -Force -Path $dir | Out-Null
if (-not (Test-Path -LiteralPath $dir)) { Write-Output 'The backup folder could not be created. Nothing was changed.'; exit 1 }
& bcdedit.exe /export (Join-Path $dir 'bcd-backup') 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0 -and $bcdTodo.Count) { $bcdTodo = @(); Write-Output 'The boot configuration could not be backed up: boot values left alone' }
$changes = New-Object Collections.Generic.List[object]
function Save-Changes { ConvertTo-Json -InputObject $changes.ToArray() -Depth 4 | Out-File -LiteralPath (Join-Path $dir 'changes.json') -Encoding ascii -Force }

# --- boot configuration -----------------------------------------------------
foreach ($b in $bcdTodo) {
    if ($b.new) { & bcdedit.exe /set $b.store $b.name $b.new 2>&1 | Out-Null } else { & bcdedit.exe /deletevalue $b.store $b.name 2>&1 | Out-Null }
    if ($LASTEXITCODE -ne 0) { Write-Output "bcd: $($b.store) $($b.name) could not be changed (still $($b.old))"; continue }
    $changes.Add([pscustomobject]@{ type = 'bcd'; store = $b.store; name = $b.name; old = $b.old }); Save-Changes
    Write-Output "bcd: $($b.store) $($b.name) $($b.old) -> $(if ($b.new) { $b.new } else { 'Windows default' })"
}

# --- registry ---------------------------------------------------------------
function Set-Default([string]$path, [string]$name, $only) {
    # removes an override; with $only it is removed only while it still holds the value the playbook writes
    $k = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
    if (-not $k -or $k.GetValueNames() -notcontains $name) { return }
    $v = $k.GetValue($name)
    if ($null -ne $only -and $v -ne $only) { return }
    $changes.Add([pscustomobject]@{ type = 'reg'; path = $path; name = $name; old = $v; kind = [string]$k.GetValueKind($name) }); Save-Changes
    Remove-ItemProperty -LiteralPath $path -Name $name -Force
    Write-Output ('restored default: ' + $path.Replace("$ccs\", '') + '\' + $name)
}
if ($Force -or $hadMitOff) {
    Set-Default $dg 'HyperVVirtualizationBasedSecurityOptout' 1
    foreach ($n in 'RequirePlatformSecurityFeatures', 'ConfigureSystemGuardLaunch', 'EnableVirtualizationBasedSecurity', 'LsaCfgFlags') { Set-Default $dg $n 0 }
    foreach ($s in 'KernelShadowStacks', 'SystemGuard', 'CredentialGuard', 'HypervisorEnforcedCodeIntegrity') { Set-Default "$dg\Scenarios\$s" 'Enabled' 0 }
    Set-Default "$dg\Scenarios\HypervisorEnforcedCodeIntegrity" 'WasEnabledBy' 0
    Set-Default $lsa 'RunAsPPL' 0
    Set-Default $kern 'DisableExceptionChainValidation' 1
    Set-Default $sm 'ProtectionMode' 0
    Set-Default $gfx 'IOMMUFlags' 0
    Set-Default $kern 'MitigationOptions' $null
    $mao = Get-Val $kern 'MitigationAuditOptions'
    if ($mao -and (@($mao | Where-Object { $_ -ne 0x22 }).Count -eq 0)) { Set-Default $kern 'MitigationAuditOptions' $null }
    Write-Output 'Memory integrity follows the Windows default again. To force it on: Windows Security > Device security > Core isolation'
}

# --- early-launch driver ----------------------------------------------------
# WdBoot is recorded in the measured boot log. Older delete-defender runs disabled it. It is only turned back on
# while Microsoft's signed file is still there, and it does not bring Defender back.
if ($wdOff) {
    $sig = Get-AuthenticodeSignature -LiteralPath $wdSys
    if ($sig.Status -eq 'Valid' -and [string]$sig.SignerCertificate.Subject -match 'O=Microsoft Corporation') {
        if (-not (Test-Path -LiteralPath $wdKey)) {
            New-Item -Path $wdKey -Force | Out-Null
            New-ItemProperty -LiteralPath $wdKey -Name 'Type' -Value 1 -PropertyType DWord -Force | Out-Null
            New-ItemProperty -LiteralPath $wdKey -Name 'ErrorControl' -Value 1 -PropertyType DWord -Force | Out-Null
            New-ItemProperty -LiteralPath $wdKey -Name 'Group' -Value 'Early-Launch' -PropertyType String -Force | Out-Null
            New-ItemProperty -LiteralPath $wdKey -Name 'ImagePath' -Value 'system32\drivers\wd\WdBoot.sys' -PropertyType ExpandString -Force | Out-Null
        }
        # 4 (disabled) is also the value to go back to when the key was missing: a disabled key behaves the same
        $changes.Add([pscustomobject]@{ type = 'reg'; path = $wdKey; name = 'Start'; old = 4; kind = 'DWord' }); Save-Changes
        New-ItemProperty -LiteralPath $wdKey -Name 'Start' -Value 0 -PropertyType DWord -Force | Out-Null
        if ((Get-Val $wdKey 'Start') -eq 0) { Write-Output 'early-launch driver WdBoot turned back on (measured boot log)' } else { Write-Output 'WdBoot is protected and could not be turned back on' }
    } else { Write-Output 'WdBoot.sys has no valid Microsoft signature: left off. "sfc /scannow" can repair it' }
}

# --- drivers left by tuning tools the playbook installed ----------------------
if ($Force) {
    $own = @((Join-Path $env:ProgramData 'ReimaginedOS\ryzenadj'), (Join-Path $env:ProgramData 'ReimaginedOS\lhm'), (Join-Path $env:ProgramFiles 'ReimaginedOS\ThrottleStop')) | Where-Object { Test-Path -LiteralPath $_ }
    if ($own) {
        foreach ($t in 'ReimaginedOS\RyzenUndervolt', 'ReimaginedOS\ThrottleStop') { & schtasks.exe /delete /tn $t /f 2>&1 | Out-Null }
        Get-Process | Where-Object { $p = $_.Path; $p -and @($own | Where-Object { $p -like "$_\*" }).Count } | Stop-Process -Force
        foreach ($d in Get-CimInstance Win32_SystemDriver) {
            $img = [string]$d.PathName -replace '^\\\?\?\\', ''
            if (@($own | Where-Object { $img -like "$_\*" }).Count) { & sc.exe stop $d.Name 2>&1 | Out-Null; & sc.exe delete $d.Name 2>&1 | Out-Null; Write-Output "driver removed: $($d.Name)" }
        }
        foreach ($o in $own) {
            Get-ChildItem -LiteralPath $o -Filter '*.ini' | Copy-Item -Destination $dir -Force
            Remove-Item -LiteralPath $o -Recurse -Force
            Write-Output "tuning tool removed: $o"
        }
        Write-Output 'If auto-tune had undervolted this PC, that ends at the next restart'
    }
}
Write-Output "kernel protection restored (backup: $dir) - REBOOT to apply"
exit 0
