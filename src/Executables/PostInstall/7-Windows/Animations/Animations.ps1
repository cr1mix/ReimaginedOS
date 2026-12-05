param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -ErrorAction Stop).MinAnimate } catch { $v='1' }; 'DET|v_anim|' + $(if($v -eq '1'){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
    Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name MinAnimate -Value '1' -Force; Write-Output 'Animations enabled'
} else {
    Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name MinAnimate -Value '0' -Force; Write-Output 'Animations disabled (playbook default)'
}
try { & rundll32.exe user32.dll,UpdatePerUserSystemParameters 2>&1 | Out-Null; Write-Output 'applied live (no reboot needed)' } catch { Write-Output 'reboot to apply' }
exit 0