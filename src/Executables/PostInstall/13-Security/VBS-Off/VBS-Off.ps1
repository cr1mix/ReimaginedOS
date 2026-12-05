if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { Write-Output 'Run as administrator - nothing was changed.'; exit 1 }
$ErrorActionPreference = 'SilentlyContinue'
$dg = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
foreach ($k in @($dg, "$dg\Scenarios\HypervisorEnforcedCodeIntegrity", "$dg\Scenarios\KernelShadowStacks", "$dg\Scenarios\CredentialGuard")) {
    if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k -Force | Out-Null }
}
Set-ItemProperty -Path "$dg\Scenarios\HypervisorEnforcedCodeIntegrity" -Name 'Enabled' -Value 0 -Type DWord -Force
Set-ItemProperty -Path "$dg\Scenarios\KernelShadowStacks" -Name 'Enabled' -Value 0 -Type DWord -Force
Remove-ItemProperty -Path "$dg\Scenarios\KernelShadowStacks" -Name 'WasEnabledBy' -Force -ErrorAction SilentlyContinue
Set-ItemProperty -Path "$dg\Scenarios\CredentialGuard" -Name 'Enabled' -Value 0 -Type DWord -Force
Remove-ItemProperty -Path "$dg\Scenarios\CredentialGuard" -Name 'WasEnabledBy' -Force -ErrorAction SilentlyContinue
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name 'RunAsPPL' -Value 0 -Type DWord -Force
Set-ItemProperty -Path $dg -Name 'EnableVirtualizationBasedSecurity' -Value 0 -Type DWord -Force
Set-ItemProperty -Path $dg -Name 'RequirePlatformSecurityFeatures' -Value 0 -Type DWord -Force
Set-ItemProperty -Path $dg -Name 'LsaCfgFlags' -Value 0 -Type DWord -Force
Write-Host 'VBS disabled - REBOOT REQUIRED (Battlefield 6 / Valorant still need Secure Boot + TPM, VBS itself is optional)'
