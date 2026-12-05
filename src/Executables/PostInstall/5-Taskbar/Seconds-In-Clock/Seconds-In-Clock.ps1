param([ValidateSet('On','Off','Status')][string]$Mode = 'Status')
$ErrorActionPreference = 'SilentlyContinue'
if ($Mode -eq 'Status') {
    try { $v=(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -ErrorAction Stop).ShowSecondsInSystemClock } catch { $v=$null }; 'DET|v_clock|' + $(if($v -eq 1){'on'}else{'off'})
    exit 0
}
if ($Mode -eq 'On') {
                    Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowSecondsInSystemClock' -Value 1 -Type DWord -Force
                    Write-Output 'Seconds in taskbar clock enabled'
} else {
                    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowSecondsInSystemClock' -ErrorAction SilentlyContinue
                    Write-Output 'Seconds in clock removed (Windows default)'
}
exit 0