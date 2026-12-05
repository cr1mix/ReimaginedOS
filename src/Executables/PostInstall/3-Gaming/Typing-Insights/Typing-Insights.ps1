param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\input\Settings' -ErrorAction Stop).InsightsEnabled } catch { $v=$null }; 'DET|input_lat|' + $(if($v -eq 0){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKCU:\SOFTWARE\Microsoft\input\Settings' -Name 'InsightsEnabled' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    $is = 'HKLM:\SOFTWARE\Microsoft\Input\Settings'
                    if (-not (Test-Path -LiteralPath $is)) { New-Item -Path $is -Force -ErrorAction SilentlyContinue | Out-Null }
                    Set-ItemProperty -Path $is -Name 'BluebirdDTWMultiplier' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Set-ItemProperty -Path $is -Name 'DynamicAutocorrectionAllowed' -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue
                    Write-Output 'Typing insights, prediction and autocorrect data collection off'
} else {
                    Remove-ItemProperty -Path 'HKCU:\SOFTWARE\Microsoft\input\Settings' -Name 'InsightsEnabled' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Input\Settings' -Name 'BluebirdDTWMultiplier' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Input\Settings' -Name 'DisableExpressiveInputShellHotkey' -ErrorAction SilentlyContinue
                    Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Input\Settings' -Name 'DynamicAutocorrectionAllowed' -ErrorAction SilentlyContinue
                    Write-Output 'Typing insights restored (Windows default)'
}
exit 0