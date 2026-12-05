#Requires -Version 5.1
$ErrorActionPreference = 'SilentlyContinue'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) { Write-Output 'Run as administrator.'; exit 1 }
Write-Output 'NVIDIA Control Panel repair (services + presence check)'
$svc = @('NVDisplay.ContainerLocalSystem', 'NvContainerLocalSystem', 'NvContainerNetworkService')
foreach ($s in $svc) {
    try { sc.exe config $s start= auto | Out-Null } catch {}
    try { Start-Service -Name $s -ErrorAction Stop; Write-Output ('service started: ' + $s) }
    catch { Write-Output ('service set auto, starts at reboot: ' + $s) }
}
$classic = Join-Path $env:ProgramFiles 'NVIDIA Corporation\Control Panel Client\nvcplui.exe'
$store = Get-AppxPackage -Name 'NVIDIACorp.NVIDIAControlPanel' -ErrorAction SilentlyContinue | Select-Object -First 1
if ((Test-Path -LiteralPath $classic) -or $store) {
    Write-Output 'NVIDIA Control Panel found. Reboot, then open it (right-click desktop).'
} else {
    Write-Output 'NVIDIA Control Panel NOT found on this system.'
    Write-Output 'Install it from the Microsoft Store: https://apps.microsoft.com/detail/9NF8H0H7WMLT'
    Write-Output '(needs Store + ClipSVC; if you removed the Store, reinstall your NVIDIA DCH driver instead)'
    Write-Output 'Fallback: 2-GPU\Nvidia-Profile\nvidiaProfileInspector.exe has the same settings, no panel needed.'
}
exit 0