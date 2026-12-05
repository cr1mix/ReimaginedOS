# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
param([switch]$Auto, [switch]$Force)
$ErrorActionPreference = 'SilentlyContinue'
if (-not $Auto -and -not $Force) { $Auto = $true }

$dg   = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
$sm   = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
$kern = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
$lsa  = 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'

function Remove-Val([string]$path, [string]$name) {
    if ((Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction SilentlyContinue) -ne $null) {
        Remove-ItemProperty -LiteralPath $path -Name $name -Force -ErrorAction SilentlyContinue
        Write-Output ('restored default: ' + $path.Replace('HKLM:\SYSTEM\CurrentControlSet\', '') + '\' + $name)
    }
}
function Get-BcdLine([string]$name) {
    $l = & bcdedit.exe /enum '{current}' 2>$null | Select-String -Pattern ('^\s*' + $name + '\s') | Select-Object -First 1
    if ($l) { return $l.Line.Trim() } else { return $null }
}

$bcdList = @('integrityservices')
if ($Force) { $bcdList = @('integrityservices', 'nointegritychecks', 'testsigning', 'debug', 'bootdebug', 'disableelamdrivers') }
foreach ($b in $bcdList) {
    $cur = Get-BcdLine $b
    if ($cur) { & bcdedit.exe /deletevalue '{current}' $b 2>&1 | Out-Null; Write-Output ('bcd: ' + $b + ' back to default (was: ' + $cur + ')') }
}
$nx = Get-BcdLine 'nx'
if ($nx -match 'AlwaysOff') { & bcdedit.exe /set '{current}' nx OptIn 2>&1 | Out-Null; Write-Output 'bcd: DEP was AlwaysOff -> OptIn (anticheats refuse DEP off)' }

$optOut = (Get-ItemProperty -LiteralPath $dg -Name 'HyperVVirtualizationBasedSecurityOptout' -ErrorAction SilentlyContinue).HyperVVirtualizationBasedSecurityOptout
$mo = (Get-ItemProperty -LiteralPath $kern -Name 'MitigationOptions' -ErrorAction SilentlyContinue).MitigationOptions
$allOff = $false
if ($mo) { $allOff = (@($mo | Where-Object { $_ -ne 0x22 }).Count -eq 0) }
$hadMitOff = ($optOut -eq 1) -or $allOff
if ($Auto -and -not $hadMitOff) { Write-Output 'kernel protection: no leftovers from an older mitigations-off run - nothing to restore'; exit 0 }

$hv = Get-BcdLine 'hypervisorlaunchtype'
if ($hv -match '\sOff$') { & bcdedit.exe /set hypervisorlaunchtype auto 2>&1 | Out-Null; Write-Output 'bcd: hypervisorlaunchtype Off -> Auto' }
foreach ($n in @('HyperVVirtualizationBasedSecurityOptout', 'RequirePlatformSecurityFeatures', 'ConfigureSystemGuardLaunch', 'EnableVirtualizationBasedSecurity', 'LsaCfgFlags')) { Remove-Val $dg $n }
foreach ($s in @('KernelShadowStacks', 'SystemGuard', 'CredentialGuard')) {
    $p = Join-Path $dg ('Scenarios\' + $s)
    if ((Get-ItemProperty -LiteralPath $p -Name 'Enabled' -ErrorAction SilentlyContinue).Enabled -eq 0) { Remove-Val $p 'Enabled' }
}
$hvci = Join-Path $dg 'Scenarios\HypervisorEnforcedCodeIntegrity'
if ((Get-ItemProperty -LiteralPath $hvci -Name 'WasEnabledBy' -ErrorAction SilentlyContinue).WasEnabledBy -eq 0) { Remove-Val $hvci 'WasEnabledBy' }
Write-Output 'Memory integrity (HVCI) left as-is - turn it on in Windows Security > Device security > Core isolation if you want it'

if ((Get-ItemProperty -LiteralPath $lsa -Name 'RunAsPPL' -ErrorAction SilentlyContinue).RunAsPPL -eq 0) { Remove-Val $lsa 'RunAsPPL' }
if ((Get-ItemProperty -LiteralPath $kern -Name 'DisableExceptionChainValidation' -ErrorAction SilentlyContinue).DisableExceptionChainValidation -eq 1) { Remove-Val $kern 'DisableExceptionChainValidation' }
if ((Get-ItemProperty -LiteralPath $sm -Name 'ProtectionMode' -ErrorAction SilentlyContinue).ProtectionMode -eq 0) { Remove-Val $sm 'ProtectionMode' }
if ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'IOMMUFlags' -ErrorAction SilentlyContinue).IOMMUFlags -eq 0) { Remove-Val 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' 'IOMMUFlags' }
Remove-Val $kern 'MitigationOptions'
$mao = (Get-ItemProperty -LiteralPath $kern -Name 'MitigationAuditOptions' -ErrorAction SilentlyContinue).MitigationAuditOptions
if ($mao -and (@($mao | Where-Object { $_ -ne 0x22 }).Count -eq 0)) { Remove-Val $kern 'MitigationAuditOptions' }
Write-Output 'kernel protection restored - REBOOT to apply'
exit 0
