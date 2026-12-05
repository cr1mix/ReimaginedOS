param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Control Panel\Accessibility\StickyKeys' -ErrorAction Stop).Flags } catch { $v='510' }; 'DET|v_sticky|' + $(if("$v" -eq '506'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -Path 'HKCU:\Control Panel\Accessibility\StickyKeys' -Name Flags -Value '506' -Type String -Force; Write-Output 'Sticky Keys prompt off'
} else {
    Set-ItemProperty -Path 'HKCU:\Control Panel\Accessibility\StickyKeys' -Name Flags -Value '510' -Type String -Force; Write-Output 'Sticky Keys prompt restored'
}
exit 0