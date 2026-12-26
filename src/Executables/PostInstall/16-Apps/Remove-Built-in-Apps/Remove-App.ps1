param([Parameter(Mandatory)][string]$Families, [string]$Capability = '')
# ReimaginedOS - Copyright (C) ReimaginedOS and cr1mix | GPLv3 or later
# Removes one built-in app for every user. The card Restore built-in apps puts it back.
$ErrorActionPreference = 'SilentlyContinue'
foreach ($f in $Families -split '\|') {
    Get-AppxPackage -AllUsers -Name $f | ForEach-Object { Remove-AppxPackage -Package $_.PackageFullName -AllUsers; Write-Output "removed $($_.Name)" }
    Get-AppxProvisionedPackage -Online | Where-Object DisplayName -like $f | ForEach-Object { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName | Out-Null; Write-Output "deprovisioned $($_.DisplayName)" }
}
if ($Capability) {
    Get-WindowsCapability -Online | Where-Object { $_.Name -like "$Capability~*" -and $_.State -eq 'Installed' } | ForEach-Object { Remove-WindowsCapability -Online -Name $_.Name | Out-Null; Write-Output "removed capability $($_.Name)" }
}
Write-Output 'done'
exit 0
