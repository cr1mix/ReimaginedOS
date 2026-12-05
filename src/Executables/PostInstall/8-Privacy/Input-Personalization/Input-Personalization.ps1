param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\InputPersonalization' -ErrorAction Stop).RestrictImplicitInkCollection } catch { $v=$null }; 'DET|priv_input|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitInkCollection' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitTextCollection' -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue
                    if (-not (Test-Path -LiteralPath 'HKCU:\Software\Microsoft\Personalization\Settings')) { New-Item -Path 'HKCU:\Software\Microsoft\Personalization\Settings' -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Personalization\Settings' -Name 'AcceptedPrivacyPolicy' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'Inking & typing personalization blocked'
} else {
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitInkCollection' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitTextCollection' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Personalization\Settings' -Name 'AcceptedPrivacyPolicy' -ErrorAction SilentlyContinue
                    Write-Output 'Inking & typing personalization restored'
}
exit 0