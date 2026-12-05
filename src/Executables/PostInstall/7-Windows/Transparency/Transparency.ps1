param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop).EnableTransparency } catch { $v=1 }; 'DET|v_transp|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name EnableTransparency -Value 1 -Type DWord -Force -ErrorAction SilentlyContinue; Write-Output 'Transparency enabled'
} else {
    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -Name EnableTransparency -Value 0 -Type DWord -Force -ErrorAction SilentlyContinue; Write-Output 'Transparency disabled'
}
exit 0