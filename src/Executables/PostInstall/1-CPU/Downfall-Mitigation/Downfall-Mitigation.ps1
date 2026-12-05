param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
$mm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
$gds = 0x2000000
if ($Mode -eq 'Status') {
    try { $v = (Get-ItemProperty -LiteralPath $mm -Name 'FeatureSettingsOverride' -ErrorAction Stop).FeatureSettingsOverride } catch { $v = 0 }
    'DET|downfall_off|' + $(if (([int]$v -band $gds) -ne 0) { 'on' } else { 'off' })
    exit 0
}
if ($Mode -eq 'On') {
    $curO = 0
    $curM = 0
    try { $curO = [int](Get-ItemProperty -LiteralPath $mm -Name 'FeatureSettingsOverride' -ErrorAction Stop).FeatureSettingsOverride } catch {}
    try { $curM = [int](Get-ItemProperty -LiteralPath $mm -Name 'FeatureSettingsOverrideMask' -ErrorAction Stop).FeatureSettingsOverrideMask } catch {}
    Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -Value ($curO -bor $gds) -Type DWord -Force
    Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -Value ($curM -bor $gds) -Type DWord -Force
    Write-Output 'Downfall/GDS mitigation off - reboot required (security trade-off!)'
} else {
    $curO = 0
    $curM = 0
    try { $curO = [int](Get-ItemProperty -LiteralPath $mm -Name 'FeatureSettingsOverride' -ErrorAction Stop).FeatureSettingsOverride } catch {}
    try { $curM = [int](Get-ItemProperty -LiteralPath $mm -Name 'FeatureSettingsOverrideMask' -ErrorAction Stop).FeatureSettingsOverrideMask } catch {}
    $newO = $curO -band (-bnot $gds)
    $newM = $curM -band (-bnot $gds)
    if ($newO -eq 0) { Remove-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverride' -Value $newO -Type DWord -Force }
    if ($newM -eq 0) { Remove-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -ErrorAction SilentlyContinue }
    else { Set-ItemProperty -Path $mm -Name 'FeatureSettingsOverrideMask' -Value $newM -Type DWord -Force }
    Write-Output 'Downfall/GDS mitigation restored - reboot required'
}
exit 0