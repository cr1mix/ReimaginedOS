param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
$bits = 0x3
function Get-MmValue([string]$name) {
    try { return [int](Get-ItemProperty -LiteralPath $mm -Name $name -ErrorAction Stop).$name } catch { return $null }
}
if ($Mode -eq 'Status') {
    $o = Get-MmValue 'FeatureSettingsOverride'
    $m = Get-MmValue 'FeatureSettingsOverrideMask'
    'DET|cpu_spectre|' + $(if ($null -ne $o -and (($o -band $bits) -eq $bits) -and $null -ne $m -and (($m -band $bits) -eq $bits)) { 'on' } else { 'off' })
    exit 0
}
$curO = Get-MmValue 'FeatureSettingsOverride'; if ($null -eq $curO) { $curO = 0 }
$curM = Get-MmValue 'FeatureSettingsOverrideMask'; if ($null -eq $curM) { $curM = 0 }
if ($Mode -eq 'On') {
    Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -Value ($curO -bor $bits) -Type DWord -Force
    Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -Value ($curM -bor $bits) -Type DWord -Force
    Write-Output 'Spectre/Meltdown mitigations off - reboot required (security trade-off!)'
} else {
    $newO = $curO -band (-bnot $bits)
    $newM = $curM -band (-bnot $bits)
    if ($newO -eq 0) { Remove-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -Value $newO -Type DWord -Force }
    if ($newM -eq 0) { Remove-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -Value $newM -Type DWord -Force }
    Write-Output 'CPU security mitigations restored - reboot required'
}
exit 0
