#Requires -Version 5.1
$ErrorActionPreference = 'SilentlyContinue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Output 'Run as administrator.'; exit 1 }
Write-Output 'ReimaginedOS stability repair (display, WiFi, sensors, fonts, restore points)'
$svc = @('NVDisplay.ContainerLocalSystem', 'NvContainerLocalSystem', 'NvContainerNetworkService',
'dispbrokerdesktopsvc', 'DisplayEnhancementService', 'DsmSvc', 'DevQueryBroker', 'VaultSvc',
'FontCache', 'FontCache3.0.0.0', 'TimeBrokerSvc', 'CDPSvc', 'QWAVE', 'WbioSrvc',
'TextInputManagementService', 'PenService', 'SensorService', 'SensorDataService', 'SensrSvc',
'swprv', 'ShellHWDetection', 'DeviceAssociationService', 'WlanSvc', 'Wcmsvc', 'NcbService',
'RmSvc', 'Dhcp', 'Dnscache', 'NlaSvc', 'netprofm')
$defs = @{}
try {
    $bk = 'C:\ReimaginedOS-ServiceBackup\windows-default-services.reg'
    if (Test-Path -LiteralPath $bk) {
        $cur = ''
        Get-Content -LiteralPath $bk -ErrorAction Stop | ForEach-Object {
            if ($_ -match '^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\([^\]]+)\]') { $cur = $Matches[1] }
            elseif ($_ -match '"Start"=dword:([0-9a-fA-F]+)' -and $cur -ne '') { $defs[$cur] = [Convert]::ToInt32($Matches[1], 16); $cur = '' }
        }
    }
} catch {}
$autoCore = @('Dhcp', 'Dnscache', 'NlaSvc', 'netprofm', 'WlanSvc', 'Wcmsvc', 'FontCache')
$ok = 0; $set = 0
foreach ($s in $svc) {
    $k = 'HKLM:\SYSTEM\CurrentControlSet\Services\' + $s
    if (-not (Test-Path -LiteralPath $k)) { continue }
    $want = $null
    if ($defs.ContainsKey($s)) { $want = $defs[$s] }
    elseif ($s -in $autoCore) { $want = 2 }
    else {
        $now = (Get-ItemProperty -LiteralPath $k -Name Start -ErrorAction SilentlyContinue).Start
        if ($now -eq 4) { $want = 3 }
    }
    if ($null -ne $want -and $want -ne 4) {
        try { Set-ItemProperty -LiteralPath $k -Name Start -Value $want -Type DWord -Force -ErrorAction Stop; $set++ } catch {}
    }
    if ($want -eq 2) { try { Start-Service -Name $s -ErrorAction Stop; $ok++ } catch {} }
}
Write-Output ('services restored to their Windows defaults: ' + $set + '/' + $svc.Count + ($(if ($defs.Count) { ' (from backup)' } else { ' (no backup found - disabled ones set to Manual)' })) + ', ' + $ok + ' started now')
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' -Name 'OverlayTestMode' -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\WcmSvc\wifinetworkmanager\config' -Name 'AutoConnectAllowedOEM' -ErrorAction SilentlyContinue
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WcmSvc\GroupPolicy' -Name 'fMinimizeConnections' -ErrorAction SilentlyContinue
Write-Output 'display/wifi registry restored to Windows defaults'
try { schtasks /change /tn '\Microsoft\Windows\WindowsColorSystem\Calibration Loader' /enable | Out-Null; Write-Output 'color-profile loader task re-enabled' } catch {}
$dev = 0
$pnpNames = @('WAN Miniport *', 'NDIS Virtual Network Adapter Enumerator', 'Microsoft Wi-Fi Direct Virtual Adapter', 'Bluetooth Device (Personal Area Network)', 'Microsoft RRAS Root Enumerator', 'Microsoft Kernel Debug Network Adapter', 'Microsoft Radio Device Enumeration Bus')
try {
    $found = Get-PnpDevice -FriendlyName $pnpNames -ErrorAction Stop
    foreach ($d in $found) { try { Enable-PnpDevice -InstanceId $d.InstanceId -Confirm:$false -ErrorAction Stop; $dev++ } catch {} }
    Write-Output ('PnP network devices re-enabled: ' + $dev)
} catch { Write-Output 'PnP re-enable skipped' }
Write-Output 'For NVIDIA Control Panel also run 2-GPU\Nvidia-Control-Panel\Nvidia-Control-Panel-Repair.cmd'
Write-Output 'Reboot now.'
exit 0