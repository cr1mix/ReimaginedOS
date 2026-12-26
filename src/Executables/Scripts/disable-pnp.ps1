# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later - see LICENSE.txt
$ErrorActionPreference = 'SilentlyContinue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { exit 0 }

# Not in this list on purpose: 'PCI Data Acquisition and Signal Processing Controller' and 'PCI standard RAM Controller'.
# Those are the names Windows gives Intel Dynamic Tuning (DPTF/IPF) and shared SRAM while their driver is missing;
# 0.2.0 disabled them, and Dynamic Tuning controls the power limits on many Intel laptops.
$devices = @(
    'AMD Controller Emulation',
    'AMD Crash Defender',
    'Legacy device',
    'System Speaker',
    'Communications Port (COM1)',
    'Microsoft GS Wavetable Synth',
    'Microsoft Kernel Debug Network Adapter'
)


$disabled = 0
$found = Get-PnpDevice -FriendlyName $devices -ErrorAction SilentlyContinue
try {
    @($found | Select-Object FriendlyName, InstanceId, Status, Class) | ConvertTo-Json -Depth 2 | Out-File (Join-Path 'C:\ReimaginedOS-ServiceBackup' $(if (Test-Path -LiteralPath 'C:\ReimaginedOS-ServiceBackup\pnp-snapshot.json') { 'pnp-snapshot-last.json' } else { 'pnp-snapshot.json' })) -Encoding ascii -Force
} catch {}
foreach ($d in $found) {
    if ($d.Status -eq 'OK' -or $d.Status -eq 'Degraded') {
        try {
            $d | Disable-PnpDevice -Confirm:$false -ErrorAction Stop
            $disabled++
        } catch {
        }
    }
}
exit 0