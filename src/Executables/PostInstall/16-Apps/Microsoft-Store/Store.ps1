param([ValidateSet('Install', 'Repair', 'Remove')][string]$Action = 'Install')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Install / Repair: undoes what the playbook blocks, then installs the Store through winget, or "wsreset -i" when
# winget is missing. Both download it from Microsoft. Remove: takes the Store out again and blocks its return.
$ErrorActionPreference = 'SilentlyContinue'
$pol = 'HKLM:\SOFTWARE\Policies\Microsoft\WindowsStore'
function Clear-StoreBlock {
    foreach ($n in 'RemoveWindowsStore', 'DisableStoreApps', 'AutoDownload') { Remove-ItemProperty -Path $pol -Name $n -Force -ErrorAction SilentlyContinue }
    foreach ($s in 'InstallService', 'ClipSVC', 'AppXSvc', 'AppReadiness', 'LicenseManager', 'PushToInstall', 'wlidsvc', 'TokenBroker', 'DoSvc') {
        $k = "HKLM:\SYSTEM\CurrentControlSet\Services\$s"
        if ((Get-ItemProperty $k -ErrorAction SilentlyContinue).Start -eq 4) {
            # through the service manager: a bare registry write only counts after a reboot (the service stays
            # "disabled" until then); the registry write is the fallback for protected services
            sc.exe config $s start= demand | Out-Null
            if ($LASTEXITCODE -ne 0) { Set-ItemProperty $k -Name Start -Value 3 -Type DWord -Force }
            Write-Output "service $s set to manual"
        }
    }
}
function Install-StoreWinget {
    $wg = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $wg) { Write-Output 'winget not found'; return }
    Write-Output 'installing the Microsoft Store through winget (msstore source, needs internet)'
    # background installs stay queued at 0% while "apps may not run in the background" is enforced: lift it meanwhile
    $bgKey = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'
    $bgOld = (Get-ItemProperty $bgKey -ErrorAction SilentlyContinue).LetAppsRunInBackground
    if ($null -ne $bgOld) { Remove-ItemProperty $bgKey -Name LetAppsRunInBackground; gpupdate.exe /target:computer /force | Out-Null }
    try { & $wg.Source install --id 9WZDNCRFJBMP --exact --source msstore --silent --accept-package-agreements --accept-source-agreements --disable-interactivity }
    finally { if ($null -ne $bgOld) { Set-ItemProperty $bgKey -Name LetAppsRunInBackground -Value $bgOld -Type DWord } }
    Write-Output "winget exit code $LASTEXITCODE"
}
function Test-Store { [bool](Get-AppxPackage -AllUsers -Name 'Microsoft.WindowsStore' -ErrorAction SilentlyContinue) }

if ($Action -eq 'Remove') {
    Get-AppxPackage -AllUsers -Name 'Microsoft.WindowsStore' | Remove-AppxPackage -AllUsers -ErrorAction SilentlyContinue
    Get-AppxProvisionedPackage -Online | Where-Object DisplayName -eq 'Microsoft.WindowsStore' | Remove-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Out-Null
    New-Item -Path $pol -Force | Out-Null; Set-ItemProperty -Path $pol -Name RemoveWindowsStore -Value 1 -Type DWord -Force
    if (Test-Store) { Write-Output 'Windows would not remove the Microsoft Store.'; exit 1 }
    Write-Output 'Microsoft Store removed'
    exit 0
}

Clear-StoreBlock
Remove-Item -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\Deprovisioned\Microsoft.WindowsStore_8wekyb3d8bbwe' -Recurse -Force
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Appx\AppxAllUserStore\EndOfLife' | ForEach-Object { Remove-Item -LiteralPath (Join-Path $_.PSPath 'Microsoft.WindowsStore_8wekyb3d8bbwe') -Recurse -Force }
if ($Action -eq 'Install' -and -not (Test-Store)) { Install-StoreWinget }
if ($Action -eq 'Repair' -or -not (Test-Store)) {
    Write-Output 'running wsreset -i (downloads the Store from Microsoft, needs internet; can take a few minutes)'
    Start-Process -FilePath "$env:SystemRoot\System32\wsreset.exe" -ArgumentList '-i' -Wait -WindowStyle Hidden
    for ($i = 0; $i -lt 60 -and -not (Test-Store); $i++) { Start-Sleep -Seconds 5 }
}
if (Test-Store) { Write-Output 'Microsoft Store installed' } else { Write-Output 'Microsoft Store install FAILED - check the internet connection and try Repair' ; exit 1 }
exit 0
