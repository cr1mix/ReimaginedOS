$ErrorActionPreference = 'SilentlyContinue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { exit 0 }

$devices = @(
    'AMD Controller Emulation',
    'AMD Crash Defender',
    'Intel(R) Platform Monitoring Technology Device',
    'Legacy device',
    'PCI Data Acquisition and Signal Processing Controller',
    'PCI standard RAM Controller',
    'System Speaker',
    'Communications Port (COM1)',
    'Microsoft GS Wavetable Synth',
    'Microsoft Kernel Debug Network Adapter'
)


$disabled = 0
$found = Get-PnpDevice -FriendlyName $devices -ErrorAction SilentlyContinue
try {
    @($found | Select-Object FriendlyName, InstanceId, Status, Class) | ConvertTo-Json -Depth 2 | Out-File (Join-Path 'C:\ReimaginedOS-ServiceBackup' 'pnp-snapshot.json') -Encoding ascii -Force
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